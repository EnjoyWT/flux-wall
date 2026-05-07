import XCTest
@testable import FluxWallCore

@MainActor
final class WallspaceExplorePageServiceTests: XCTestCase {
    func testLoadsExploreModulesInLatestCategoriesPopularShape() async throws {
        let service = WallspaceExplorePageService(
            categoriesLoader: FakeWallspaceCategoriesLoader(
                response: WallspaceCategoriesResponse(categories: [
                    WallspaceCategory(id: 1, name: "Nature", wallpaperKey: 123, isActive: true),
                    WallspaceCategory(id: 3, name: "Anime", wallpaperKey: 456, isActive: true),
                    WallspaceCategory(id: 9, name: "Sci-fi", wallpaperKey: 789, isActive: false)
                ])
            ),
            wallpaperLoader: FakeWallspaceWallpaperListingLoader(
                modeResponses: [
                    "recent": wallpapersResponse([wallpaperRecord(key: 101, title: "Latest Hero")]),
                    "download": wallpapersResponse([wallpaperRecord(key: 202, title: "Popular Hero")])
                ],
                categoryResponses: [:]
            ),
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: try makeCacheRoot()
        )

        let page = try await service.load(forceRefresh: true)

        XCTAssertEqual(page.categories.map(\.name), ["Nature", "Anime"])
        XCTAssertEqual(page.latest.title, "Latest Wallpapers")
        XCTAssertEqual(page.latest.items.map(\.id), ["101"])
        XCTAssertEqual(page.popular.title, "Most Popular Wallpapers")
        XCTAssertEqual(page.popular.items.map(\.id), ["202"])
    }

    func testDecodesLivePaginationFields() throws {
        let data = """
        {
          "wallpapers": [],
          "pagination": {
            "page": 1,
            "limit": 8,
            "next_page": 2,
            "has_more": true,
            "mode": "recent",
            "type": null
          }
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(WallspaceWallpaperFeedResponse.self, from: data)

        XCTAssertEqual(response.pagination?.page, 1)
        XCTAssertEqual(response.pagination?.limit, 8)
        XCTAssertEqual(response.pagination?.nextPage, 2)
        XCTAssertEqual(response.pagination?.hasMore, true)
        XCTAssertEqual(response.pagination?.mode, "recent")
    }

    func testLoadsCategoryDetailUsingCategoryEndpoint() async throws {
        let service = WallspaceExplorePageService(
            categoriesLoader: FakeWallspaceCategoriesLoader(
                response: WallspaceCategoriesResponse(categories: [])
            ),
            wallpaperLoader: FakeWallspaceWallpaperListingLoader(
                modeResponses: [:],
                categoryResponses: [
                    14: wallpapersResponse([wallpaperRecord(key: 404, title: "Fantasy Hero")])
                ]
            ),
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: try makeCacheRoot()
        )

        let section = try await service.loadCategory(id: 14, name: "Fantasy", forceRefresh: true)

        XCTAssertEqual(section.title, "Fantasy")
        XCTAssertEqual(section.items.map(\.id), ["404"])
        XCTAssertEqual(section.items.first?.posterURL?.absoluteString, "https://media.example.test/wallpaper/404/poster.webp")
    }

    func testReusesCachedExplorePageUntilForcedRefresh() async throws {
        let categoriesLoader = CyclingCategoriesLoader(responses: [
            WallspaceCategoriesResponse(categories: [
                WallspaceCategory(id: 1, name: "Nature", wallpaperKey: 123, isActive: true)
            ]),
            WallspaceCategoriesResponse(categories: [
                WallspaceCategory(id: 2, name: "Space", wallpaperKey: 456, isActive: true)
            ])
        ])
        let wallpaperLoader = CyclingWallpaperListingLoader(responses: [
            wallpapersResponse([wallpaperRecord(key: 101, title: "Latest A")]),
            wallpapersResponse([wallpaperRecord(key: 202, title: "Latest B")])
        ])
        let service = WallspaceExplorePageService(
            categoriesLoader: categoriesLoader,
            wallpaperLoader: wallpaperLoader,
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: try makeCacheRoot()
        )

        let first = try await service.load(forceRefresh: true)
        let cached = try await service.load()
        let refreshed = try await service.load(forceRefresh: true)

        XCTAssertEqual(first.categories.map(\.name), ["Nature"])
        XCTAssertEqual(cached.categories.map(\.name), ["Nature"])
        XCTAssertEqual(refreshed.categories.map(\.name), ["Space"])
    }

    private func wallpapersResponse(_ wallpapers: [WallspaceWallpaperRecord]) -> WallspaceWallpaperFeedResponse {
        WallspaceWallpaperFeedResponse(wallpapers: wallpapers, pagination: nil)
    }

    private func wallpaperRecord(key: Int64, title: String) -> WallspaceWallpaperRecord {
        WallspaceWallpaperRecord(
            key: key,
            title: title,
            downloads: 42,
            creator: "Harsh",
            likes: 7,
            resolutionWidth: 3840,
            resolutionHeight: 2160,
            fileSize: 44_000_000,
            durationSeconds: 18,
            isPro: false
        )
    }

    private func makeCacheRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }
}

private struct FakeWallspaceCategoriesLoader: WallspaceCategoriesLoading {
    let response: WallspaceCategoriesResponse

    func fetchCategories(forceRefresh: Bool) async throws -> WallspaceCategoriesResponse {
        response
    }
}

private struct FakeWallspaceWallpaperListingLoader: WallspaceWallpaperListingLoading {
    let modeResponses: [String: WallspaceWallpaperFeedResponse]
    let categoryResponses: [Int: WallspaceWallpaperFeedResponse]

    func fetchWallpapers(mode: String, limit: Int, page: Int, type: String?, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        modeResponses[mode] ?? WallspaceWallpaperFeedResponse(wallpapers: [], pagination: nil)
    }

    func fetchWallpapers(categoryID: Int, limit: Int, page: Int, sortBy: String, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        categoryResponses[categoryID] ?? WallspaceWallpaperFeedResponse(wallpapers: [], pagination: nil)
    }
}

private actor CyclingCategoriesLoader: WallspaceCategoriesLoading {
    private let responses: [WallspaceCategoriesResponse]
    private var index = 0

    init(responses: [WallspaceCategoriesResponse]) {
        self.responses = responses
    }

    func fetchCategories(forceRefresh: Bool) async throws -> WallspaceCategoriesResponse {
        let response = responses[min(index, responses.count - 1)]
        index += 1
        return response
    }
}

private actor CyclingWallpaperListingLoader: WallspaceWallpaperListingLoading {
    private let responses: [WallspaceWallpaperFeedResponse]
    private var index = 0

    init(responses: [WallspaceWallpaperFeedResponse]) {
        self.responses = responses
    }

    func fetchWallpapers(mode: String, limit: Int, page: Int, type: String?, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        let response = responses[min(index, responses.count - 1)]
        index += 1
        return response
    }

    func fetchWallpapers(categoryID: Int, limit: Int, page: Int, sortBy: String, forceRefresh: Bool) async throws -> WallspaceWallpaperFeedResponse {
        WallspaceWallpaperFeedResponse(wallpapers: [], pagination: nil)
    }
}
