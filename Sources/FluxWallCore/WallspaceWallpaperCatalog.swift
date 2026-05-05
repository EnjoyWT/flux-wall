import Foundation

public struct WallspaceWallpaperItem: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let creator: String?
    public let downloads: Int
    public let likes: Int
    public let resolutionWidth: Int?
    public let resolutionHeight: Int?
    public let fileSize: Int?
    public let durationSeconds: Int?
    public let isPro: Bool
    public let posterURL: URL?
    public let previewURL: URL?

    public init(
        id: String,
        title: String,
        creator: String? = nil,
        downloads: Int = 0,
        likes: Int = 0,
        resolutionWidth: Int? = nil,
        resolutionHeight: Int? = nil,
        fileSize: Int? = nil,
        durationSeconds: Int? = nil,
        isPro: Bool = false,
        posterURL: URL? = nil,
        previewURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.creator = creator
        self.downloads = downloads
        self.likes = likes
        self.resolutionWidth = resolutionWidth
        self.resolutionHeight = resolutionHeight
        self.fileSize = fileSize
        self.durationSeconds = durationSeconds
        self.isPro = isPro
        self.posterURL = posterURL
        self.previewURL = previewURL
    }
}

public struct WallspaceWallpaperSection: Equatable {
    public let title: String
    public let subtitle: String?
    public let items: [WallspaceWallpaperItem]

    public init(title: String, subtitle: String? = nil, items: [WallspaceWallpaperItem]) {
        self.title = title
        self.subtitle = subtitle
        self.items = items
    }
}

public struct WallspaceWallpaperCatalog: Equatable {
    public let cacheRoot: URL
    public let heroCarousel: WallspaceWallpaperSection
    public let trending: WallspaceWallpaperSection
    public let editorsPick: WallspaceWallpaperSection

    public var allItems: [WallspaceWallpaperItem] {
        var seen = Set<String>()
        var items: [WallspaceWallpaperItem] = []
        for item in heroCarousel.items + trending.items + editorsPick.items where !seen.contains(item.id) {
            seen.insert(item.id)
            items.append(item)
        }
        return items
    }

    public func item(id: String) -> WallspaceWallpaperItem? {
        allItems.first { $0.id == id }
    }
}

public final class WallspaceCacheCatalogLoader {
    public static var defaultCacheRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/Wallspace", isDirectory: true)
    }

    private let cacheRoot: URL
    private let fileManager: FileManager

    public init(cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot, fileManager: FileManager = .default) {
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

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
            defaultTitle: "Wallspace Picks",
            defaultSubtitle: "Curated wallpapers"
        )

        if hero.items.isEmpty && trending.items.isEmpty && editors.items.isEmpty {
            return fallbackCatalog()
        }

        return WallspaceWallpaperCatalog(
            cacheRoot: cacheRoot,
            heroCarousel: hero,
            trending: trending,
            editorsPick: editors
        )
    }

    public func cacheStats() -> (posters: Int, previews: Int, previewHD: Int) {
        (
            posters: countFiles(in: cacheRoot.appendingPathComponent("images/posters", isDirectory: true), extensions: imageExtensions),
            previews: countFiles(in: cacheRoot.appendingPathComponent("videos/preview", isDirectory: true), extensions: ["mp4"]),
            previewHD: countFiles(in: cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true), extensions: ["mp4"])
        )
    }

    private func loadCachedHomeResponse() -> WallspaceHomeResponse? {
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
            resolutionWidth: record.resolutionWidth,
            resolutionHeight: record.resolutionHeight,
            fileSize: record.fileSize,
            durationSeconds: record.durationSeconds,
            isPro: record.isPro ?? false,
            posterURL: posterURL(for: id),
            previewURL: previewURL(for: id)
        )
    }

    private func fallbackCatalog() -> WallspaceWallpaperCatalog {
        let items = localPreviewVideoURLs().map { url in
            let id = url.deletingPathExtension().lastPathComponent
            return WallspaceWallpaperItem(
                id: id,
                title: "Motion \(id)",
                posterURL: posterURL(for: id),
                previewURL: url
            )
        }

        return WallspaceWallpaperCatalog(
            cacheRoot: cacheRoot,
            heroCarousel: WallspaceWallpaperSection(title: "Local Videos", items: items),
            trending: WallspaceWallpaperSection(title: "Latest Collection", items: []),
            editorsPick: WallspaceWallpaperSection(title: "Wallspace Picks", items: [])
        )
    }

    private func localPreviewVideoURLs() -> [URL] {
        let directories = [
            cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true),
            cacheRoot.appendingPathComponent("videos/preview", isDirectory: true),
            cacheRoot.appendingPathComponent("videos", isDirectory: true)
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

    private func previewURL(for id: String) -> URL? {
        let candidates = [
            cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/preview/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/\(id).mp4")
        ]
        return candidates.first { fileManager.fileExists(atPath: $0.path) }
    }

    private func posterURL(for id: String) -> URL? {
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

        let pool = posterPool()
        guard !pool.isEmpty else {
            return nil
        }

        return pool[stableIndex(for: id, count: pool.count)]
    }

    private func posterPool() -> [URL] {
        let directories = [
            cacheRoot.appendingPathComponent("images/posters", isDirectory: true),
            cacheRoot.appendingPathComponent("images/thumbnails", isDirectory: true)
        ]
        return directories.flatMap { directory in
            ((try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )) ?? [])
                .filter { imageExtensions.contains($0.pathExtension.lowercased()) }
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func countFiles(in directory: URL, extensions: Set<String>) -> Int {
        (((try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { extensions.contains($0.pathExtension.lowercased()) })
            .count
    }

    private func stableIndex(for id: String, count: Int) -> Int {
        var value: UInt64 = 1_469_598_103_934_665_603
        for byte in id.utf8 {
            value ^= UInt64(byte)
            value &*= 1_099_511_628_211
        }
        return Int(value % UInt64(count))
    }

    private var imageExtensions: Set<String> {
        ["webp", "png", "jpg", "jpeg"]
    }
}

private struct WallspaceCacheEntry: Decodable {
    let data: String
}

private struct WallspaceHomeResponse: Decodable {
    let heroCarousel: WallspaceSectionResponse?
    let trending: WallspaceSectionResponse?
    let editorsPick: WallspaceSectionResponse?

    enum CodingKeys: String, CodingKey {
        case heroCarousel = "hero_carousel"
        case trending
        case editorsPick = "editors_pick"
    }
}

private struct WallspaceSectionResponse: Decodable {
    let title: String?
    let subtitle: String?
    let data: [WallspaceWallpaperRecord]
}

private struct WallspaceWallpaperRecord: Decodable {
    let key: Int64
    let title: String
    let downloads: Int?
    let creator: String?
    let likes: Int?
    let resolutionWidth: Int?
    let resolutionHeight: Int?
    let fileSize: Int?
    let durationSeconds: Int?
    let isPro: Bool?

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case downloads
        case creator
        case likes
        case resolutionWidth = "resolution_width"
        case resolutionHeight = "resolution_height"
        case fileSize = "file_size"
        case durationSeconds = "duration_seconds"
        case isPro = "is_pro"
    }
}
