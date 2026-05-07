import Foundation

public protocol WallspaceHTTPSession: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
    func download(from url: URL) async throws -> (URL, URLResponse)
}

extension URLSession: WallspaceHTTPSession {}
extension URLSession {
    public func download(from url: URL) async throws -> (URL, URLResponse) {
        try await download(from: url, delegate: nil)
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

public final class WallspaceAPIService: WallspaceHomePageLoading, @unchecked Sendable {
    private let session: WallspaceHTTPSession
    private let configuration: WallspaceAPIConfiguration

    public init(
        session: WallspaceHTTPSession = URLSession.shared,
        configuration: WallspaceAPIConfiguration = .live
    ) {
        self.session = session
        self.configuration = configuration
    }

    public func fetchHomePage() async throws -> WallspaceHomeResponse {
        var request = URLRequest(url: configuration.apiBaseURL.appendingPathComponent("get-home-page"))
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

        return try JSONDecoder().decode(WallspaceHomeResponse.self, from: data)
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
            previewURL: localPreviewURL(for: id) ?? remotePreviewURL(for: id)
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
            .appendingPathComponent("previewhd.mp4")
    }

    private func localPreviewURL(for id: String) -> URL? {
        let candidates = [
            cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/preview/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/\(id).mp4")
        ]

        return candidates.first { fileManager.fileExists(atPath: $0.path) }?.standardizedFileURL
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
