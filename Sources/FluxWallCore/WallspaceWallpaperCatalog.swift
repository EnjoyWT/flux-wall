import Foundation

public struct WallspaceWallpaperItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let creator: String?
    public let downloads: Int
    public let likes: Int
    public let categoryID: Int?
    public let resolutionWidth: Int?
    public let resolutionHeight: Int?
    public let fileSize: Int?
    public let durationSeconds: Int?
    public let isPro: Bool
    public let posterURL: URL?
    public let previewURL: URL?
    public let previewHDURL: URL?
    public let masterURL: URL?

    public init(
        id: String,
        title: String,
        creator: String? = nil,
        downloads: Int = 0,
        likes: Int = 0,
        categoryID: Int? = nil,
        resolutionWidth: Int? = nil,
        resolutionHeight: Int? = nil,
        fileSize: Int? = nil,
        durationSeconds: Int? = nil,
        isPro: Bool = false,
        posterURL: URL? = nil,
        previewURL: URL? = nil,
        previewHDURL: URL? = nil,
        masterURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.creator = creator
        self.downloads = downloads
        self.likes = likes
        self.categoryID = categoryID
        self.resolutionWidth = resolutionWidth
        self.resolutionHeight = resolutionHeight
        self.fileSize = fileSize
        self.durationSeconds = durationSeconds
        self.isPro = isPro
        self.posterURL = posterURL
        self.previewURL = previewURL
        self.previewHDURL = previewHDURL
        self.masterURL = masterURL
    }
}

public struct WallspaceWallpaperSection: Equatable, Sendable {
    public let title: String
    public let subtitle: String?
    public let items: [WallspaceWallpaperItem]

    public init(title: String, subtitle: String? = nil, items: [WallspaceWallpaperItem]) {
        self.title = title
        self.subtitle = subtitle
        self.items = items
    }
}

public struct WallspaceWallpaperCatalog: Equatable, Sendable {
    public let cacheRoot: URL
    public let heroCarousel: WallspaceWallpaperSection
    public let trending: WallspaceWallpaperSection
    public let editorsPick: WallspaceWallpaperSection
    public let custom: WallspaceWallpaperSection

    public var allItems: [WallspaceWallpaperItem] {
        var seen = Set<String>()
        var items: [WallspaceWallpaperItem] = []
        let allSections = [heroCarousel, trending, editorsPick, custom]
        for section in allSections {
            for item in section.items where !seen.contains(item.id) {
                seen.insert(item.id)
                items.append(item)
            }
        }
        return items
    }

    public func item(id: String) -> WallspaceWallpaperItem? {
        allItems.first { $0.id == id }
    }
}

// 增加资源状态检查扩展
extension WallspaceWallpaperItem {
    public func hasLocalPreviewHD(
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) -> Bool {
        localPreviewHDURL(cacheRoot: cacheRoot, fileManager: fileManager) != nil
    }

    public func localPreviewHDURL(
        cacheRoot: URL = FluxWallCachePaths.root,
        fileManager: FileManager = .default
    ) -> URL? {
        let candidate = localPreviewHDCandidate(cacheRoot: cacheRoot)
        if fileManager.fileExists(atPath: candidate.path) {
            return candidate.standardizedFileURL
        }

        if let previewHDURL, previewHDURL.isFileURL, fileManager.fileExists(atPath: previewHDURL.path) {
            return previewHDURL.standardizedFileURL
        }

        return nil
    }

    public var hasLocalPreviewHD: Bool {
        hasLocalPreviewHD()
    }

    public var localPreviewHDURL: URL? {
        localPreviewHDURL()
    }

    private func localPreviewHDCandidate(cacheRoot: URL) -> URL {
        cacheRoot
            .appendingPathComponent("videos/previewhd", isDirectory: true)
            .appendingPathComponent("\(id).mp4")
    }
}

public final class WallspaceCacheCatalogLoader {
    public static var defaultCacheRoot: URL {
        FluxWallCachePaths.root
    }

    private let cacheRoot: URL
    private let fileManager: FileManager
    private let mediaBaseURL: URL
    private let customItemsProvider: @MainActor () -> [WallspaceWallpaperItem]

    public init(
        cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot,
        fileManager: FileManager = .default,
        mediaBaseURL: URL = WallspaceAPIConfiguration.live.mediaBaseURL,
        customItemsProvider: @escaping @MainActor () -> [WallspaceWallpaperItem] = { CustomVideoManager.shared.loadCustomVideos() }
    ) {
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
        self.mediaBaseURL = mediaBaseURL
        self.customItemsProvider = customItemsProvider
    }

    @MainActor
    public func load() throws -> WallspaceWallpaperCatalog {
        guard let home = loadCachedHomeResponse() else {
            return fallbackCatalog()
        }

        let hero = makeSection(
            response: home.heroCarousel,
            defaultTitle: "Featured",
            defaultSubtitle: nil
        )
        let trending = makeSection(
            response: home.trending,
            defaultTitle: "Latest Collection",
            defaultSubtitle: "Most recent community wallpapers"
        )
        let editors = makeSection(
            response: home.editorsPick,
            defaultTitle: "FluxWall's Picks",
            defaultSubtitle: "Curated wallpapers"
        )

        if hero.items.isEmpty && trending.items.isEmpty && editors.items.isEmpty {
            return fallbackCatalog()
        }

        return WallspaceWallpaperCatalog(
            cacheRoot: cacheRoot,
            heroCarousel: hero,
            trending: trending,
            editorsPick: editors,
            custom: WallspaceWallpaperSection(title: "Custom Videos", items: customItemsProvider())
        )
    }

    public func cacheStats() -> (posters: Int, previews: Int, previewHD: Int) {
        (
            posters: countFiles(in: cacheRoot.appendingPathComponent("images/posters", isDirectory: true), extensions: imageExtensions),
            previews: countFiles(in: cacheRoot.appendingPathComponent("videos/preview", isDirectory: true), extensions: ["mp4"]),
            previewHD: countFiles(in: cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true), extensions: ["mp4"])
        )
    }

    public func hasLocalPreviewHD(for item: WallspaceWallpaperItem) -> Bool {
        item.hasLocalPreviewHD(cacheRoot: cacheRoot, fileManager: fileManager)
    }

    func loadCachedHomeResponse() -> WallspaceHomeResponse? {
        let apiCacheURL = cacheRoot.appendingPathComponent("api_cache.json")
        guard let data = try? Data(contentsOf: apiCacheURL),
              let cache = try? JSONDecoder().decode([String: WallspaceCacheEntry].self, from: data),
              let entry = cache.first(where: { $0.key.contains("get-home-page") })?.value,
              let decodedData = Data(base64Encoded: entry.data)
        else {
            return nil
        }

        return try? JSONDecoder().decode(WallspaceHomeResponse.self, from: decodedData)
    }

    private func makeSection(
        response: WallspaceSectionResponse?,
        defaultTitle: String,
        defaultSubtitle: String?
    ) -> WallspaceWallpaperSection {
        let records = response?.data ?? []
        return WallspaceWallpaperSection(
            title: response?.title ?? defaultTitle,
            subtitle: response?.subtitle ?? defaultSubtitle,
            items: records.map(makeItem(from:))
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
            categoryID: record.categoryID,
            resolutionWidth: record.resolutionWidth,
            resolutionHeight: record.resolutionHeight,
            fileSize: record.fileSize,
            durationSeconds: record.durationSeconds,
            isPro: record.isPro ?? false,
            posterURL: localPosterURL(for: id) ?? remotePosterURL(for: id),
            previewURL: localPreviewURL(for: id) ?? remotePreviewURL(for: id),
            previewHDURL: localPreviewHDURL(for: id) ?? remotePreviewHDURL(for: id),
            masterURL: masterURL(for: id)
        )
    }

    @MainActor
    private func fallbackCatalog() -> WallspaceWallpaperCatalog {
        let items = localPreviewVideoURLs().map { url in
            let id = url.deletingPathExtension().lastPathComponent
            return WallspaceWallpaperItem(
                id: id,
                title: "Motion \(id)",
                posterURL: localPosterURL(for: id) ?? remotePosterURL(for: id),
                previewURL: url,
                previewHDURL: localPreviewHDURL(for: id) ?? url,
                masterURL: masterURL(for: id)
            )
        }

        return WallspaceWallpaperCatalog(
            cacheRoot: cacheRoot,
            heroCarousel: WallspaceWallpaperSection(title: "Local Videos", items: items),
            trending: WallspaceWallpaperSection(title: "Latest Collection", items: []),
            editorsPick: WallspaceWallpaperSection(title: "FluxWall's Picks", items: []),
            custom: WallspaceWallpaperSection(title: "Custom Videos", items: customItemsProvider())
        )
    }

    private func localPreviewVideoURLs() -> [URL] {
        let directories = [
            cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true),
            cacheRoot.appendingPathComponent("videos/preview", isDirectory: true)
        ]
        var seen = Set<String>()
        var urls: [URL] = []

        for directory in directories {
            let files = ((try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )) ?? [])
                .filter { $0.pathExtension.lowercased() == "mp4" }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

            for file in files {
                let id = file.deletingPathExtension().lastPathComponent
                guard !seen.contains(id) else {
                    continue
                }
                seen.insert(id)
                urls.append(file)
            }
        }

        return urls
    }

    private func localPreviewURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("videos/preview/\(id).mp4")
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        return candidate
    }

    private func localPreviewHDURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4")
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        return candidate.standardizedFileURL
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

    private func masterURL(for id: String) -> URL {
        if let localMasterURL = localMasterURL(for: id) {
            return localMasterURL
        }

        return mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("master.mp4")
    }

    private func localMasterURL(for id: String) -> URL? {
        let candidate = cacheRoot.appendingPathComponent("Wallpapers/\(id).mp4")
        return fileManager.fileExists(atPath: candidate.path) ? candidate : nil
    }

    private func localPosterURL(for id: String) -> URL? {
        let keyedDirectories = [
            cacheRoot.appendingPathComponent("images/posters", isDirectory: true),
            cacheRoot.appendingPathComponent("images/thumbnails", isDirectory: true)
        ]

        for directory in keyedDirectories {
            for ext in imageExtensions {
                let candidate = directory.appendingPathComponent("\(id).\(ext)")
                if fileManager.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }

        return nil
    }

    private func remotePosterURL(for id: String) -> URL {
        mediaBaseURL
            .appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent("poster.webp")
    }

    private func countFiles(in directory: URL, extensions: Set<String>) -> Int {
        (((try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { extensions.contains($0.pathExtension.lowercased()) })
            .count
    }

    private var imageExtensions: Set<String> {
        ["webp", "png", "jpg", "jpeg"]
    }
}

public struct WallspaceCacheEntry: Codable, Sendable {
    public let data: String

    public init(data: String) {
        self.data = data
    }
}

public struct WallspaceHomeResponse: Codable, Sendable {
    public let heroCarousel: WallspaceSectionResponse?
    public let trending: WallspaceSectionResponse?
    public let editorsPick: WallspaceSectionResponse?

    public init(
        heroCarousel: WallspaceSectionResponse?,
        trending: WallspaceSectionResponse?,
        editorsPick: WallspaceSectionResponse?
    ) {
        self.heroCarousel = heroCarousel
        self.trending = trending
        self.editorsPick = editorsPick
    }

    enum CodingKeys: String, CodingKey {
        case heroCarousel = "hero_carousel"
        case trending
        case editorsPick = "editors_pick"
    }
}

public struct WallspaceSectionResponse: Codable, Sendable {
    public let title: String?
    public let subtitle: String?
    public let data: [WallspaceWallpaperRecord]

    public init(title: String?, subtitle: String?, data: [WallspaceWallpaperRecord]) {
        self.title = title
        self.subtitle = subtitle
        self.data = data
    }
}

public struct WallspaceWallpaperRecord: Codable, Equatable, Sendable {
    public let key: Int64
    public let title: String
    public let downloads: Int?
    public let creator: String?
    public let likes: Int?
    public let categoryID: Int?
    public let isMonochrome: Bool?
    public let resolutionWidth: Int?
    public let resolutionHeight: Int?
    public let fileSize: Int?
    public let durationSeconds: Int?
    public let isPro: Bool?
    public let forLockscreen: Bool?
    public let createdAt: String?

    public init(
        key: Int64,
        title: String,
        downloads: Int?,
        creator: String?,
        likes: Int?,
        categoryID: Int? = nil,
        isMonochrome: Bool? = nil,
        resolutionWidth: Int?,
        resolutionHeight: Int?,
        fileSize: Int?,
        durationSeconds: Int?,
        isPro: Bool?,
        forLockscreen: Bool? = nil,
        createdAt: String? = nil
    ) {
        self.key = key
        self.title = title
        self.downloads = downloads
        self.creator = creator
        self.likes = likes
        self.categoryID = categoryID
        self.isMonochrome = isMonochrome
        self.resolutionWidth = resolutionWidth
        self.resolutionHeight = resolutionHeight
        self.fileSize = fileSize
        self.durationSeconds = durationSeconds
        self.isPro = isPro
        self.forLockscreen = forLockscreen
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case downloads
        case creator
        case likes
        case categoryID = "category_id"
        case isMonochrome = "is_monochrome"
        case resolutionWidth = "resolution_width"
        case resolutionHeight = "resolution_height"
        case fileSize = "file_size"
        case durationSeconds = "duration_seconds"
        case isPro = "is_pro"
        case forLockscreen = "for_lockscreen"
        case createdAt = "created_at"
    }
}
