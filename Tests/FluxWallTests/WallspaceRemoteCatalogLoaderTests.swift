import XCTest
@testable import FluxWallCore

@MainActor
final class WallspaceRemoteCatalogLoaderTests: XCTestCase {
    func testLoadsHomeSectionsFromRemoteAPIResponse() async throws {
        let cacheRoot = try makeCacheRoot()
        let loader = WallspaceRemoteCatalogLoader(
            homePageService: FakeWallspaceHomePageService(
                response: WallspaceHomeResponse(
                    heroCarousel: WallspaceSectionResponse(
                        title: nil,
                        subtitle: nil,
                        data: [wallpaperRecord(key: 111, title: "Hero Motion", duration: 25)]
                    ),
                    trending: WallspaceSectionResponse(
                        title: "Latest Collection",
                        subtitle: "Recent wallpapers",
                        data: [wallpaperRecord(key: 222, title: "Trending Motion", duration: 12)]
                    ),
                    editorsPick: WallspaceSectionResponse(
                        title: "Curated Picks",
                        subtitle: "Selected wallpapers",
                        data: [wallpaperRecord(key: 333, title: "Editor Motion", duration: 8)]
                    )
                )
            ),
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: cacheRoot,
            customItemsProvider: { [] }
        )

        let catalog = try await loader.load(forceRefresh: true)

        XCTAssertEqual(catalog.heroCarousel.items.map(\.id), ["111"])
        XCTAssertEqual(catalog.heroCarousel.items.first?.title, "Hero Motion")
        XCTAssertEqual(catalog.trending.title, "Latest Collection")
        XCTAssertEqual(catalog.trending.subtitle, "Recent wallpapers")
        XCTAssertEqual(catalog.editorsPick.items.map(\.id), ["333"])
        XCTAssertEqual(catalog.allItems.map(\.id), ["111", "222", "333"])
    }

    func testBuildsRemoteMediaURLsFromWallpaperKey() async throws {
        let cacheRoot = try makeCacheRoot()
        let loader = WallspaceRemoteCatalogLoader(
            homePageService: FakeWallspaceHomePageService(
                response: WallspaceHomeResponse(
                    heroCarousel: WallspaceSectionResponse(
                        title: nil,
                        subtitle: nil,
                        data: [wallpaperRecord(key: 444, title: "Remote Motion", duration: 10)]
                    ),
                    trending: nil,
                    editorsPick: nil
                )
            ),
            mediaBaseURL: URL(string: "https://s4.wallspace.app/wallpaper")!,
            cacheRoot: cacheRoot,
            customItemsProvider: { [] }
        )

        let catalog = try await loader.load(forceRefresh: true)
        let item = try XCTUnwrap(catalog.heroCarousel.items.first)

        XCTAssertEqual(item.posterURL?.absoluteString, "https://s4.wallspace.app/wallpaper/444/poster.webp")
        XCTAssertEqual(item.previewURL?.absoluteString, "https://s4.wallspace.app/wallpaper/444/preview.mp4")
        XCTAssertEqual(item.previewHDURL?.absoluteString, "https://s4.wallspace.app/wallpaper/444/previewhd.mp4")
        XCTAssertEqual(item.masterURL?.absoluteString, "https://s4.wallspace.app/wallpaper/444/master.mp4")
    }

    func testLoaderBuildsMasterWallpaperURLInSource() throws {
        let source = try String(contentsOf: wallspaceRemoteCatalogLoaderSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains(".appendingPathComponent(\"master.mp4\")"))
        XCTAssertTrue(source.contains(".appendingPathComponent(\"preview.mp4\")"))
        XCTAssertTrue(source.contains(".appendingPathComponent(\"previewhd.mp4\")"))
        XCTAssertTrue(source.contains("previewHDURL: localPreviewHDURL(for: id) ?? remotePreviewHDURL(for: id)"))
        XCTAssertTrue(source.contains("masterURL: localMasterURL(for: id) ?? remoteMasterURL(for: id)"))
    }

    func testReusesCachedHomeResponseUntilForcedRefresh() async throws {
        let service = CountingWallspaceHomePageService(responses: [
            WallspaceHomeResponse(
                heroCarousel: WallspaceSectionResponse(
                    title: nil,
                    subtitle: nil,
                    data: [wallpaperRecord(key: 111, title: "First Hero", duration: 25)]
                ),
                trending: nil,
                editorsPick: nil
            ),
            WallspaceHomeResponse(
                heroCarousel: WallspaceSectionResponse(
                    title: nil,
                    subtitle: nil,
                    data: [wallpaperRecord(key: 222, title: "Refreshed Hero", duration: 30)]
                ),
                trending: nil,
                editorsPick: nil
            )
        ])
        let customItemsBox = CustomItemsBox(items: [
            WallspaceWallpaperItem(id: "custom-a", title: "Custom A", creator: "Me", downloads: 0, likes: 0, resolutionWidth: 1920, resolutionHeight: 1080, fileSize: 1, durationSeconds: 5, isPro: false, posterURL: nil, previewURL: nil)
        ])
        let loader = WallspaceRemoteCatalogLoader(
            homePageService: service,
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: try makeCacheRoot(),
            customItemsProvider: { customItemsBox.items }
        )

        let firstCatalog = try await loader.load(forceRefresh: true)
        customItemsBox.items = [WallspaceWallpaperItem(id: "custom-b", title: "Custom B", creator: "Me", downloads: 0, likes: 0, resolutionWidth: 1920, resolutionHeight: 1080, fileSize: 1, durationSeconds: 5, isPro: false, posterURL: nil, previewURL: nil)]
        let cachedCatalog = try await loader.load()
        let refreshedCatalog = try await loader.load(forceRefresh: true)

        XCTAssertEqual(firstCatalog.heroCarousel.items.first?.title, "First Hero")
        XCTAssertEqual(cachedCatalog.heroCarousel.items.first?.title, "First Hero")
        XCTAssertEqual(cachedCatalog.custom.items.map(\.id), ["custom-b"])
        XCTAssertEqual(refreshedCatalog.heroCarousel.items.first?.title, "Refreshed Hero")
        let callCount = await service.recordedCallCount()
        XCTAssertEqual(callCount, 2)
    }

    func testPrefersLocallyCachedAssetsWhenAvailable() async throws {
        let cacheRoot = try makeCacheRoot()
        try makeDirectory(cacheRoot.appendingPathComponent("images/posters", isDirectory: true))
        try makeDirectory(cacheRoot.appendingPathComponent("videos/preview", isDirectory: true))
        try makeDirectory(cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true))
        try Data("poster".utf8).write(to: cacheRoot.appendingPathComponent("images/posters/444.webp"))
        try Data("preview".utf8).write(to: cacheRoot.appendingPathComponent("videos/preview/444.mp4"))
        try Data("video".utf8).write(to: cacheRoot.appendingPathComponent("videos/previewhd/444.mp4"))

        let loader = WallspaceRemoteCatalogLoader(
            homePageService: FakeWallspaceHomePageService(
                response: WallspaceHomeResponse(
                    heroCarousel: WallspaceSectionResponse(
                        title: nil,
                        subtitle: nil,
                        data: [wallpaperRecord(key: 444, title: "Cached Motion", duration: 10)]
                    ),
                    trending: nil,
                    editorsPick: nil
                )
            ),
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: cacheRoot,
            customItemsProvider: { [] }
        )

        let catalog = try await loader.load()
        let item = try XCTUnwrap(catalog.heroCarousel.items.first)

        XCTAssertEqual(item.posterURL?.path, cacheRoot.appendingPathComponent("images/posters/444.webp").path)
        XCTAssertEqual(item.previewURL?.path, cacheRoot.appendingPathComponent("videos/preview/444.mp4").path)
        XCTAssertEqual(item.previewHDURL?.path, cacheRoot.appendingPathComponent("videos/previewhd/444.mp4").path)
    }

    func testPersistsFetchedHomeResponseIntoAPICache() async throws {
        let cacheRoot = try makeCacheRoot()
        let loader = WallspaceRemoteCatalogLoader(
            homePageService: FakeWallspaceHomePageService(
                response: WallspaceHomeResponse(
                    heroCarousel: WallspaceSectionResponse(
                        title: nil,
                        subtitle: nil,
                        data: [wallpaperRecord(key: 777, title: "Persisted Hero", duration: 18)]
                    ),
                    trending: nil,
                    editorsPick: nil
                )
            ),
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: cacheRoot,
            customItemsProvider: { [] }
        )

        _ = try await loader.load(forceRefresh: true)
        let cachedCatalog = try WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }).load()

        XCTAssertEqual(cachedCatalog.heroCarousel.items.first?.title, "Persisted Hero")
    }

    func testUsesDiskCachedHomeResponseBeforeRemoteFetch() async throws {
        let cacheRoot = try makeCacheRoot()
        try writeAPICache(
            at: cacheRoot,
            home: [
                "hero_carousel": ["data": [wallpaperJSON(key: 321, title: "Green Flame Dragon", duration: 18)]]
            ]
        )
        let service = CountingWallspaceHomePageService(responses: [
            WallspaceHomeResponse(
                heroCarousel: WallspaceSectionResponse(
                    title: nil,
                    subtitle: nil,
                    data: [wallpaperRecord(key: 999, title: "Remote Hero", duration: 20)]
                ),
                trending: nil,
                editorsPick: nil
            )
        ])
        let loader = WallspaceRemoteCatalogLoader(
            homePageService: service,
            mediaBaseURL: URL(string: "https://media.example.test/wallpaper")!,
            cacheRoot: cacheRoot,
            customItemsProvider: { [] }
        )

        let cachedCatalog = try await loader.load()
        let callCount = await service.recordedCallCount()

        XCTAssertEqual(cachedCatalog.heroCarousel.items.first?.title, "Green Flame Dragon")
        XCTAssertEqual(callCount, 0)
    }

    private func wallpaperRecord(key: Int64, title: String, duration: Int) -> WallspaceWallpaperRecord {
        WallspaceWallpaperRecord(
            key: key,
            title: title,
            downloads: 42,
            creator: "Harsh",
            likes: 7,
            resolutionWidth: 3840,
            resolutionHeight: 2160,
            fileSize: 44_000_000,
            durationSeconds: duration,
            isPro: false
        )
    }

    private func makeCacheRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try makeDirectory(url)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func makeDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    private func wallpaperJSON(key: Int, title: String, duration: Int) -> [String: Any] {
        [
            "key": key,
            "title": title,
            "downloads": 42,
            "creator": "Harsh",
            "likes": 7,
            "resolution_width": 3840,
            "resolution_height": 2160,
            "file_size": 44_000_000,
            "duration_seconds": duration,
            "is_pro": false
        ]
    }

    private func wallspaceRemoteCatalogLoaderSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallCore/WallspaceRemoteCatalog.swift")
    }

    private func writeAPICache(at cacheRoot: URL, home: [String: Any]) throws {
        let homeData = try JSONSerialization.data(withJSONObject: home)
        let encodedHome = homeData.base64EncodedString()
        let apiCache: [String: Any] = [
            "GET_https://dvivcibhncrefmnjtjeq.supabase.co/functions/v1/get-home-page": [
                "data": encodedHome,
                "timestamp": 1
            ]
        ]
        let cacheData = try JSONSerialization.data(withJSONObject: apiCache)
        try cacheData.write(to: cacheRoot.appendingPathComponent("api_cache.json"))
    }
}

private struct FakeWallspaceHomePageService: WallspaceHomePageLoading {
    let response: WallspaceHomeResponse

    func fetchHomePage() async throws -> WallspaceHomeResponse {
        response
    }
}

private actor CountingWallspaceHomePageService: WallspaceHomePageLoading {
    private let responses: [WallspaceHomeResponse]
    private var callCount = 0

    init(responses: [WallspaceHomeResponse]) {
        self.responses = responses
    }

    func recordedCallCount() -> Int {
        callCount
    }

    func fetchHomePage() async throws -> WallspaceHomeResponse {
        let index = min(callCount, responses.count - 1)
        callCount += 1
        return responses[index]
    }
}

@MainActor
private final class CustomItemsBox {
    var items: [WallspaceWallpaperItem]

    init(items: [WallspaceWallpaperItem]) {
        self.items = items
    }
}
