import Foundation

@MainActor
public protocol WallspaceExplorePageLoading: AnyObject, Sendable {
    func load(forceRefresh: Bool) async throws -> WallspaceExplorePage
    func loadCategory(id: Int, name: String, forceRefresh: Bool) async throws -> WallspaceWallpaperSection
}

public protocol WallspaceExploreListingLoading: Sendable {
    func loadPage(for target: WallspaceExploreListingTarget, page: Int, forceRefresh: Bool) async throws -> WallspaceExploreListingPage
}

public protocol WallspaceCategoriesLoading: Sendable {
    func fetchCategories(forceRefresh: Bool) async throws -> WallspaceCategoriesResponse
}

public protocol WallspaceWallpaperListingLoading: Sendable {
    func fetchWallpapers(mode: String, limit: Int, page: Int, type: String?, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse
    func fetchWallpapers(categoryID: Int, limit: Int, page: Int, sortBy: String, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse
}

public struct WallspaceCategory: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let wallpaperKey: Int64?
    public let isActive: Bool

    public init(id: Int, name: String, wallpaperKey: Int64?, isActive: Bool) {
        self.id = id
        self.name = name
        self.wallpaperKey = wallpaperKey
        self.isActive = isActive
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name = "category_name"
        case wallpaperKey = "wallpaper_key"
        case isActive = "is_active"
    }
}

public struct WallspaceCategoriesResponse: Codable, Equatable, Sendable {
    public let categories: [WallspaceCategory]

    public init(categories: [WallspaceCategory]) {
        self.categories = categories
    }
}

public struct WallspacePagination: Codable, Equatable, Sendable {
    public let page: Int?
    public let limit: Int?
    public let totalPages: Int?
    public let total: Int?
    public let nextPage: Int?
    public let hasMore: Bool?
    public let mode: String?
    public let type: String?
    public let sortBy: String?

    public init(
        page: Int? = nil,
        limit: Int? = nil,
        totalPages: Int? = nil,
        total: Int? = nil,
        nextPage: Int? = nil,
        hasMore: Bool? = nil,
        mode: String? = nil,
        type: String? = nil,
        sortBy: String? = nil
    ) {
        self.page = page
        self.limit = limit
        self.totalPages = totalPages
        self.total = total
        self.nextPage = nextPage
        self.hasMore = hasMore
        self.mode = mode
        self.type = type
        self.sortBy = sortBy
    }

    enum CodingKeys: String, CodingKey {
        case page
        case limit
        case totalPages = "total_pages"
        case total
        case nextPage = "next_page"
        case hasMore = "has_more"
        case mode
        case type
        case sortBy = "sort_by"
    }
}

public struct WallspaceWallpaperFeedResponse: Codable, Equatable, Sendable {
    public let wallpapers: [WallspaceWallpaperRecord]
    public let pagination: WallspacePagination?

    public init(wallpapers: [WallspaceWallpaperRecord], pagination: WallspacePagination?) {
        self.wallpapers = wallpapers
        self.pagination = pagination
    }
}

public enum WallspaceExploreListingTarget: Equatable, Sendable {
    case latest
    case popular
    case category(id: Int, name: String)

    public var cacheKey: String {
        switch self {
        case .latest:
            "latest"
        case .popular:
            "popular"
        case .category(let id, _):
            "category-\(id)"
        }
    }

    public var title: String {
        switch self {
        case .latest:
            "Latest Wallpapers"
        case .popular:
            "Most Popular Wallpapers"
        case .category(_, let name):
            name
        }
    }

    public var subtitle: String? {
        switch self {
        case .latest:
            "Fresh drops from the latest community uploads"
        case .popular:
            "Trending wallpapers loved by the community"
        case .category(_, let name):
            "Browse the latest wallpapers in \(name)"
        }
    }
}

public struct WallspaceExploreListingPage: Equatable, Sendable {
    public let title: String
    public let subtitle: String?
    public let items: [WallspaceWallpaperItem]
    public let pagination: WallspacePagination?

    public init(
        title: String,
        subtitle: String?,
        items: [WallspaceWallpaperItem],
        pagination: WallspacePagination?
    ) {
        self.title = title
        self.subtitle = subtitle
        self.items = items
        self.pagination = pagination
    }
}

public struct WallspaceExplorePage: Equatable, Sendable {
    public let latest: WallspaceWallpaperSection
    public let popular: WallspaceWallpaperSection
    public let categories: [WallspaceCategory]

    public init(
        latest: WallspaceWallpaperSection,
        popular: WallspaceWallpaperSection,
        categories: [WallspaceCategory]
    ) {
        self.latest = latest
        self.popular = popular
        self.categories = categories
    }
}

@MainActor
public final class WallspaceExplorePageService: WallspaceExplorePageLoading, WallspaceExploreListingLoading {
    private let categoriesLoader: any WallspaceCategoriesLoading
    private let wallpaperLoader: any WallspaceWallpaperListingLoading
    private let mediaBaseURL: URL
    private let cacheRoot: URL
    private let fileManager: FileManager
    private var cachedPage: WallspaceExplorePage?
    private var cachedCategorySections: [Int: WallspaceWallpaperSection] = [:]

    public init(
        categoriesLoader: any WallspaceCategoriesLoading = WallspaceAPIService(),
        wallpaperLoader: any WallspaceWallpaperListingLoading = WallspaceAPIService(),
        mediaBaseURL: URL = WallspaceAPIConfiguration.live.mediaBaseURL,
        cacheRoot: URL = WallspaceCacheCatalogLoader.defaultCacheRoot,
        fileManager: FileManager = .default
    ) {
        self.categoriesLoader = categoriesLoader
        self.wallpaperLoader = wallpaperLoader
        self.mediaBaseURL = mediaBaseURL
        self.cacheRoot = cacheRoot
        self.fileManager = fileManager
    }

    public func load(forceRefresh: Bool = false) async throws -> WallspaceExplorePage {
        if !forceRefresh, let cachedPage {
            return cachedPage
        }

        async let categories = categoriesLoader.fetchCategories(forceRefresh: forceRefresh)
        async let latest = wallpaperLoader.fetchWallpapers(mode: "recent", limit: 8, page: 1, type: nil, forceRefresh: forceRefresh)
        async let popular = wallpaperLoader.fetchWallpapers(mode: "download", limit: 8, page: 1, type: nil, forceRefresh: forceRefresh)

        let page = WallspaceExplorePage(
            latest: makeSection(
                title: "Latest Wallpapers",
                subtitle: "Fresh drops from the latest community uploads",
                response: try await latest
            ),
            popular: makeSection(
                title: "Most Popular Wallpapers",
                subtitle: "Trending wallpapers loved by the community",
                response: try await popular
            ),
            categories: try await categories.categories.filter(\.isActive)
        )

        cachedPage = page
        return page
    }

    public func loadCategory(id: Int, name: String, forceRefresh: Bool = false) async throws -> WallspaceWallpaperSection {
        if !forceRefresh, let cached = cachedCategorySections[id] {
            return cached
        }

        let response = try await wallpaperLoader.fetchWallpapers(
            categoryID: id,
            limit: 20,
            page: 1,
            sortBy: "latest",
            forceRefresh: forceRefresh
        )
        let section = makeSection(
            title: name,
            subtitle: "Browse the latest wallpapers in \(name)",
            response: response
        )
        cachedCategorySections[id] = section
        return section
    }

    public func loadPage(
        for target: WallspaceExploreListingTarget,
        page: Int,
        forceRefresh: Bool = false
    ) async throws -> WallspaceExploreListingPage {
        let response: WallspaceWallpaperFeedResponse

        switch target {
        case .latest:
            response = try await wallpaperLoader.fetchWallpapers(
                mode: "recent",
                limit: 8,
                page: page,
                type: nil,
                forceRefresh: forceRefresh
            )
        case .popular:
            response = try await wallpaperLoader.fetchWallpapers(
                mode: "download",
                limit: 8,
                page: page,
                type: nil,
                forceRefresh: forceRefresh
            )
        case .category(let id, _):
            response = try await wallpaperLoader.fetchWallpapers(
                categoryID: id,
                limit: 8,
                page: page,
                sortBy: "latest",
                forceRefresh: forceRefresh
            )
        }

        return WallspaceExploreListingPage(
            title: target.title,
            subtitle: target.subtitle,
            items: response.wallpapers.map(makeItem(from:)),
            pagination: response.pagination
        )
    }

    private func makeSection(
        title: String,
        subtitle: String?,
        response: WallspaceWallpaperFeedResponse
    ) -> WallspaceWallpaperSection {
        WallspaceWallpaperSection(
            title: title,
            subtitle: subtitle,
            items: response.wallpapers.map(makeItem(from:))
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
        let candidates = [
            cacheRoot.appendingPathComponent("videos/preview/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/\(id).mp4")
        ]

        return candidates.first { fileManager.fileExists(atPath: $0.path) }?.standardizedFileURL
    }

    private func localPreviewHDURL(for id: String) -> URL? {
        let candidates = [
            cacheRoot.appendingPathComponent("videos/previewhd/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/preview/\(id).mp4"),
            cacheRoot.appendingPathComponent("videos/\(id).mp4")
        ]

        return candidates.first { fileManager.fileExists(atPath: $0.path) }?.standardizedFileURL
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
}
