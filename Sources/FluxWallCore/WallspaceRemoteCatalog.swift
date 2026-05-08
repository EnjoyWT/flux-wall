import Foundation

public protocol WallspaceHTTPSession: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
    func download(from url: URL) async throws -> (URL, URLResponse)
    func download(from url: URL, progress: (@Sendable (Double) -> Void)?) async throws -> (URL, URLResponse)
}

extension URLSession: WallspaceHTTPSession {}
extension URLSession {
    public func download(from url: URL) async throws -> (URL, URLResponse) {
        try await download(from: url, delegate: nil)
    }

    public func download(from url: URL, progress: (@Sendable (Double) -> Void)?) async throws -> (URL, URLResponse) {
        guard let progress else {
            return try await download(from: url)
        }
        return try await ProgressiveWallspaceDownload.perform(url: url, progress: progress)
    }
}

private enum ProgressiveWallspaceDownload {
    static func perform(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> (URL, URLResponse) {
        let box = BridgeBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let bridge = DownloadBridge(progress: progress, continuation: continuation)
                box.bridge = bridge
                bridge.start(url: url)
            }
        } onCancel: {
            box.bridge?.cancel()
        }
    }

    private final class BridgeBox: @unchecked Sendable {
        var bridge: DownloadBridge?
    }

    private final class DownloadBridge: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        private let progress: @Sendable (Double) -> Void
        private var continuation: CheckedContinuation<(URL, URLResponse), Error>?
        private var session: URLSession?
        private var task: URLSessionDownloadTask?

        init(
            progress: @escaping @Sendable (Double) -> Void,
            continuation: CheckedContinuation<(URL, URLResponse), Error>
        ) {
            self.progress = progress
            self.continuation = continuation
        }

        func start(url: URL) {
            let configuration = URLSessionConfiguration.ephemeral
            let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            self.session = session
            let task = session.downloadTask(with: url)
            self.task = task
            task.resume()
        }

        func urlSession(
            _ session: URLSession,
            downloadTask: URLSessionDownloadTask,
            didWriteData bytesWritten: Int64,
            totalBytesWritten: Int64,
            totalBytesExpectedToWrite: Int64
        ) {
            guard totalBytesExpectedToWrite > 0 else {
                return
            }
            progress(min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1))
        }

        func urlSession(
            _ session: URLSession,
            downloadTask: URLSessionDownloadTask,
            didFinishDownloadingTo location: URL
        ) {
            guard let response = downloadTask.response else {
                finish(with: .failure(WallspaceAPIError.invalidResponse))
                return
            }

            do {
                let retainedLocation = try retainDownloadedFile(at: location, suggestedURL: downloadTask.originalRequest?.url)
                progress(1)
                finish(with: .success((retainedLocation, response)))
            } catch {
                finish(with: .failure(error))
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            guard let error else {
                return
            }
            finish(with: .failure(error))
        }

        private func finish(with result: Result<(URL, URLResponse), Error>) {
            guard let continuation else {
                cleanup()
                return
            }

            self.continuation = nil
            cleanup()
            continuation.resume(with: result)
        }

        private func cleanup() {
            task = nil
            session?.invalidateAndCancel()
            session = nil
        }

        func cancel() {
            task?.cancel()
            finish(with: .failure(CancellationError()))
        }

        private func retainDownloadedFile(at location: URL, suggestedURL: URL?) throws -> URL {
            let destinationDirectory = FileManager.default.temporaryDirectory
                .appendingPathComponent("FluxWallDownloads", isDirectory: true)
            try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

            let pathExtension = suggestedURL?.pathExtension.isEmpty == false ? suggestedURL?.pathExtension : location.pathExtension
            let destinationURL = destinationDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(pathExtension ?? "tmp")

            try FileManager.default.moveItem(at: location, to: destinationURL)
            return destinationURL.standardizedFileURL
        }
    }
}

public protocol WallspaceHomePageLoading: Sendable {
    func fetchHomePage() async throws -> WallspaceHomeResponse
}

public protocol WallspaceCatalogLoading: Sendable {
    @MainActor
    func load(forceRefresh: Bool) async throws -> WallspaceWallpaperCatalog
}

public struct WallspaceAPIConfiguration: Sendable {
    public let apiBaseURL: URL
    public let mediaBaseURL: URL
    public let anonKey: String

    public init(apiBaseURL: URL, mediaBaseURL: URL, anonKey: String) {
        self.apiBaseURL = apiBaseURL
        self.mediaBaseURL = mediaBaseURL
        self.anonKey = anonKey
    }

    public static let live = WallspaceAPIConfiguration(
        apiBaseURL: URL(string: "https://dvivcibhncrefmnjtjeq.supabase.co/functions/v1")!,
        mediaBaseURL: URL(string: "https://s4.wallspace.app/wallpaper")!,
        anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2aXZjaWJobmNyZWZtbmp0amVxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjQyNDc3MTcsImV4cCI6MjA3OTgyMzcxN30.IL4IwiHcu53oYdxh59sVMTCoa-p1EMl94Yo3RY_Qr6I"
    )
}

public enum WallspaceAPIError: LocalizedError {
    case invalidResponse
    case badStatusCode(Int)
    case missingPreviewURL

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "Wallspace API returned an invalid response."
        case .badStatusCode(let statusCode):
            "Wallspace API request failed with status code \(statusCode)."
        case .missingPreviewURL:
            "No preview video is available for this wallpaper."
        }
    }
}

public final class WallspaceAPIService: WallspaceHomePageLoading, WallspaceCategoriesLoading, WallspaceWallpaperListingLoading, @unchecked Sendable {
    private let session: WallspaceHTTPSession
    private let configuration: WallspaceAPIConfiguration
    private let cacheRoot: URL
    private let fileManager: FileManager

    public init(
        session: WallspaceHTTPSession = URLSession.shared,
        configuration: WallspaceAPIConfiguration = .live,
        cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot,
        fileManager: FileManager = .default
    ) {
        self.session = session
        self.configuration = configuration
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

    public func fetchHomePage() async throws -> WallspaceHomeResponse {
        try await request(
            path: "get-home-page",
            queryItems: [],
            responseType: WallspaceHomeResponse.self,
            forceRefresh: false
        )
    }

    public func fetchCategories(forceRefresh: Bool) async throws -> WallspaceCategoriesResponse {
        try await request(
            path: "get-categories",
            queryItems: [],
            responseType: WallspaceCategoriesResponse.self,
            forceRefresh: forceRefresh
        )
    }

    public func fetchWallpapers(mode: String, limit: Int, page: Int, type: String?, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        var queryItems = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "mode", value: mode),
            URLQueryItem(name: "page", value: String(page))
        ]
        if let type {
            queryItems.append(URLQueryItem(name: "type", value: type))
        }

        return try await request(
            path: "get-wallpapers",
            queryItems: queryItems,
            responseType: WallspaceWallpaperFeedResponse.self,
            forceRefresh: forceRefresh
        )
    }

    public func fetchWallpapers(categoryID: Int, limit: Int, page: Int, sortBy: String, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        try await request(
            path: "get-wallpapers-by-category",
            queryItems: [
                URLQueryItem(name: "category", value: String(categoryID)),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "sort_by", value: sortBy)
            ],
            responseType: WallspaceWallpaperFeedResponse.self,
            forceRefresh: forceRefresh
        )
    }

    private func request<Response: Decodable>(
        path: String,
        queryItems: [URLQueryItem],
        responseType: Response.Type,
        forceRefresh: Bool
    ) async throws -> Response {
        let url = configuredURL(path: path, queryItems: queryItems)
        if !forceRefresh, let cachedData = try loadCachedData(for: url) {
            return try JSONDecoder().decode(responseType, from: cachedData)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(configuration.anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw WallspaceAPIError.invalidResponse
        }
        guard 200 ..< 300 ~= httpResponse.statusCode else {
            throw WallspaceAPIError.badStatusCode(httpResponse.statusCode)
        }

        try persistCachedData(data, for: url)
        return try JSONDecoder().decode(responseType, from: data)
    }

    private func configuredURL(path: String, queryItems: [URLQueryItem]) -> URL {
        var components = URLComponents(url: configuration.apiBaseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        return components.url!
    }

    private func loadCachedData(for url: URL) throws -> Data? {
        let cacheURL = cacheFileURL
        guard fileManager.fileExists(atPath: cacheURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: cacheURL)
        guard let cache = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = cache["GET_\(url.absoluteString)"] as? [String: Any],
              let encodedData = entry["data"] as? String,
              let decodedData = Data(base64Encoded: encodedData)
        else {
            return nil
        }
        return decodedData
    }

    private func persistCachedData(_ data: Data, for url: URL) throws {
        try fileManager.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        let cacheURL = cacheFileURL
        let existing: [String: Any]
        if fileManager.fileExists(atPath: cacheURL.path),
           let existingData = try? Data(contentsOf: cacheURL),
           let json = try? JSONSerialization.jsonObject(with: existingData) as? [String: Any] {
            existing = json
        } else {
            existing = [:]
        }

        var updated = existing
        updated["GET_\(url.absoluteString)"] = ["data": data.base64EncodedString()]
        let serialized = try JSONSerialization.data(withJSONObject: updated, options: [.prettyPrinted, .sortedKeys])
        try serialized.write(to: cacheURL, options: .atomic)
    }

    private var cacheFileURL: URL {
        cacheRoot.appendingPathComponent("api_cache.json")
    }
}

@MainActor
public final class WallspaceRemoteCatalogLoader: WallspaceCatalogLoading {
    private let homePageService: WallspaceHomePageLoading
    private let mediaBaseURL: URL
    private let cacheRoot: URL
    private let fileManager: FileManager
    private let customItemsProvider: @MainActor () -> [WallspaceWallpaperItem]
    private var cachedHomeResponse: WallspaceHomeResponse?
    private lazy var cacheCatalogLoader = WallspaceCacheCatalogLoader(
        cacheRoot: cacheRoot,
        fileManager: fileManager,
        customItemsProvider: customItemsProvider
    )

    public init(
        homePageService: WallspaceHomePageLoading = WallspaceAPIService(),
        mediaBaseURL: URL = WallspaceAPIConfiguration.live.mediaBaseURL,
        cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot,
        fileManager: FileManager = .default,
        customItemsProvider: @escaping @MainActor () -> [WallspaceWallpaperItem] = { CustomVideoManager.shared.loadCustomVideos() }
    ) {
        self.homePageService = homePageService
        self.mediaBaseURL = mediaBaseURL
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
        self.customItemsProvider = customItemsProvider
    }

    public func load(forceRefresh: Bool = false) async throws -> WallspaceWallpaperCatalog {
        let home = try await resolvedHomeResponse(forceRefresh: forceRefresh)

        return makeCatalog(from: home)
    }

    private func resolvedHomeResponse(forceRefresh: Bool) async throws -> WallspaceHomeResponse {
        if !forceRefresh, let cachedHomeResponse {
            return cachedHomeResponse
        }

        if !forceRefresh, let cachedResponse = cacheCatalogLoader.loadCachedHomeResponse() {
            cachedHomeResponse = cachedResponse
            return cachedResponse
        }

        let response = try await homePageService.fetchHomePage()
        cachedHomeResponse = response
        try persistHomeResponse(response)
        return response
    }

    private func makeCatalog(from home: WallspaceHomeResponse) -> WallspaceWallpaperCatalog {
        return WallspaceWallpaperCatalog(
            cacheRoot: cacheRoot,
            heroCarousel: makeSection(
                response: home.heroCarousel,
                defaultTitle: "Featured",
                defaultSubtitle: nil
            ),
            trending: makeSection(
                response: home.trending,
                defaultTitle: "Latest Collection",
                defaultSubtitle: "Most recent community wallpapers"
            ),
            editorsPick: makeSection(
                response: home.editorsPick,
                defaultTitle: "Wallspace's Pick",
                defaultSubtitle: "Curated selection of the finest wallpapers"
            ),
            custom: WallspaceWallpaperSection(title: "Custom Videos", items: customItemsProvider())
        )
    }

    private func makeSection(
        response: WallspaceSectionResponse?,
        defaultTitle: String,
        defaultSubtitle: String?
    ) -> WallspaceWallpaperSection {
        WallspaceWallpaperSection(
            title: response?.title ?? defaultTitle,
            subtitle: response?.subtitle ?? defaultSubtitle,
            items: (response?.data ?? []).map(makeItem(from:))
        )
    }

    private func makeItem(from record: WallspaceWallpaperRecord) -> WallspaceWallpaperItem {
        let id = String(record.key)
        return WallspaceWallpaperItem(
            id: id,
            title: record.title,
            creator: record.creator,
            downloads: record.downloads ?? 0,
            likes: record.likes ?? 0,
            resolutionWidth: record.resolutionWidth,
            resolutionHeight: record.resolutionHeight,
            fileSize: record.fileSize,
            durationSeconds: record.durationSeconds,
            isPro: record.isPro ?? false,
            posterURL: localPosterURL(for: id) ?? remotePosterURL(for: id),
            previewURL: localPreviewURL(for: id) ?? remotePreviewURL(for: id),
            previewHDURL: localPreviewHDURL(for: id) ?? remotePreviewHDURL(for: id),
            masterURL: localMasterURL(for: id) ?? remoteMasterURL(for: id)
        )
    }

    private func remotePosterURL(for id: String) -> URL {
        mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("poster.webp")
    }

    private func remotePreviewURL(for id: String) -> URL {
        mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("preview.mp4")
    }

    private func remotePreviewHDURL(for id: String) -> URL {
        mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("previewhd.mp4")
    }

    private func remoteMasterURL(for id: String) -> URL {
        mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("master.mp4")
    }

    private func localPreviewURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("videos/preview/\(id).mp4")
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        return candidate.standardizedFileURL
    }

    private func localPreviewHDURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4")
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        return candidate.standardizedFileURL
    }

    private func localMasterURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("Wallpapers/\(id).mp4")
        return fileManager.fileExists(atPath: candidate.path) ? candidate.standardizedFileURL : nil
    }

    private func localPosterURL(for id: String) -> URL? {
        let directories = [
            cacheRoot.appendingPathComponent("images/posters", isDirectory: true),
            cacheRoot.appendingPathComponent("images/thumbnails", isDirectory: true)
        ]
        let extensions = ["webp", "png", "jpg", "jpeg"]

        for directory in directories {
            for ext in extensions {
                let candidate = directory.appendingPathComponent("\(id).\(ext)")
                if fileManager.fileExists(atPath: candidate.path) {
                    return candidate.standardizedFileURL
                }
            }
        }

        return nil
    }

    private func persistHomeResponse(_ response: WallspaceHomeResponse) throws {
        let cacheFileURL = cacheRoot.appendingPathComponent("api_cache.json")
        try fileManager.createDirectory(at: cacheRoot, withIntermediateDirectories: true)

        let encodedResponse = try JSONEncoder().encode(response).base64EncodedString()
        var cache = try existingCacheEntries(at: cacheFileURL)
        cache[apiCacheKey] = ["data": encodedResponse]

        let data = try JSONSerialization.data(withJSONObject: cache, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: cacheFileURL, options: .atomic)
    }

    private func existingCacheEntries(at url: URL) throws -> [String: Any] {
        guard fileManager.fileExists(atPath: url.path) else {
            return [:]
        }

        let data = try Data(contentsOf: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }

        return json
    }

    private var apiCacheKey: String {
        let url = WallspaceAPIConfiguration.live.apiBaseURL.appendingPathComponent("get-home-page")
        return "GET_\(url.absoluteString)"
    }
}
