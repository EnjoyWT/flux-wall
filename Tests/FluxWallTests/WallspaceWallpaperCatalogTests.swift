import XCTest
@testable import FluxWallCore

@MainActor
final class WallspaceWallpaperCatalogTests: XCTestCase {
    func testDefaultCacheRootUsesFluxWallCachePath() {
        XCTAssertTrue(WallspaceCacheCatalogLoader.defaultCacheRoot.path.hasSuffix("/Library/Caches/FluxWall"))
    }

    func testLoadsHomeSectionsFromCachedHomeResponse() throws {
        let cacheRoot = try makeCacheRoot()
        try makeDirectory(cacheRoot.appendingPathComponent("images/posters", isDirectory: true))
        try makeDirectory(cacheRoot.appendingPathComponent("videos/preview", isDirectory: true))
        try makeDirectory(cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true))
        try Data("fallback".utf8).write(to: cacheRoot.appendingPathComponent("images/posters/900.webp"))
        try Data().write(to: cacheRoot.appendingPathComponent("videos/preview/111.mp4"))
        try Data().write(to: cacheRoot.appendingPathComponent("videos/previewhd/111.mp4"))
        try Data().write(to: cacheRoot.appendingPathComponent("videos/preview/222.mp4"))
        try writeAPICache(
            at: cacheRoot,
            home: [
                "hero_carousel": ["data": [wallpaper(key: 111, title: "Hero Motion", duration: 25)]],
                "trending": [
                    "title": "Latest Collection",
                    "subtitle": "Recent wallpapers",
                    "data": [wallpaper(key: 222, title: "Trending Motion", duration: 12)]
                ],
                "editors_pick": [
                    "title": "Curated Picks",
                    "subtitle": "Selected wallpapers",
                    "data": [wallpaper(key: 333, title: "Editor Motion", duration: 8)]
                ]
            ]
        )

        let catalog = try WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }).load()

        XCTAssertEqual(catalog.heroCarousel.items.map(\.id), ["111"])
        XCTAssertEqual(catalog.heroCarousel.items.first?.title, "Hero Motion")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewURL?.lastPathComponent, "111.mp4")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewURL?.deletingLastPathComponent().lastPathComponent, "preview")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewHDURL?.lastPathComponent, "111.mp4")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewHDURL?.deletingLastPathComponent().lastPathComponent, "previewhd")
        XCTAssertEqual(catalog.heroCarousel.items.first?.posterURL?.absoluteString, "https://s4.wallspace.app/wallpaper/111/poster.webp")
        XCTAssertEqual(catalog.trending.title, "Latest Collection")
        XCTAssertEqual(catalog.trending.items.first?.previewURL?.deletingLastPathComponent().lastPathComponent, "preview")
        XCTAssertEqual(catalog.editorsPick.items.first?.previewURL?.absoluteString, "https://s4.wallspace.app/wallpaper/333/preview.mp4")
        XCTAssertEqual(catalog.editorsPick.items.first?.previewHDURL?.absoluteString, "https://s4.wallspace.app/wallpaper/333/previewhd.mp4")
        XCTAssertEqual(catalog.allItems.map(\.id), ["111", "222", "333"])
    }

    func testUsesKeyedPosterWhenAvailable() throws {
        let cacheRoot = try makeCacheRoot()
        try makeDirectory(cacheRoot.appendingPathComponent("images/posters", isDirectory: true))
        try Data("keyed".utf8).write(to: cacheRoot.appendingPathComponent("images/posters/444.webp"))
        try Data("fallback".utf8).write(to: cacheRoot.appendingPathComponent("images/posters/900.webp"))
        try writeAPICache(
            at: cacheRoot,
            home: [
                "hero_carousel": ["data": [wallpaper(key: 444, title: "Keyed Poster", duration: 10)]]
            ]
        )

        let item = try XCTUnwrap(WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }).load().heroCarousel.items.first)

        XCTAssertEqual(item.posterURL?.lastPathComponent, "444.webp")
    }

    func testDoesNotAssignUnrelatedPosterPoolImageToAPIWallpaper() throws {
        let cacheRoot = try makeCacheRoot()
        try makeDirectory(cacheRoot.appendingPathComponent("images/posters", isDirectory: true))
        try Data("unrelated".utf8).write(to: cacheRoot.appendingPathComponent("images/posters/900.webp"))
        try writeAPICache(
            at: cacheRoot,
            home: [
                "hero_carousel": ["data": [wallpaper(key: 444, title: "API Wallpaper", duration: 10)]]
            ]
        )

        let item = try XCTUnwrap(WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }).load().heroCarousel.items.first)

        XCTAssertEqual(item.posterURL?.absoluteString, "https://s4.wallspace.app/wallpaper/444/poster.webp")
    }

    func testMalformedCacheFallsBackToLocalPreviewVideos() throws {
        let cacheRoot = try makeCacheRoot()
        try makeDirectory(cacheRoot.appendingPathComponent("videos/previewhd", isDirectory: true))
        try Data("{".utf8).write(to: cacheRoot.appendingPathComponent("api_cache.json"))
        try Data().write(to: cacheRoot.appendingPathComponent("videos/previewhd/123456.mp4"))

        let catalog = try WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }).load()

        XCTAssertEqual(catalog.heroCarousel.title, "Local Videos")
        XCTAssertEqual(catalog.heroCarousel.items.map(\.id), ["123456"])
        XCTAssertEqual(catalog.heroCarousel.items.first?.title, "Motion 123456")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewURL?.lastPathComponent, "123456.mp4")
        XCTAssertEqual(catalog.heroCarousel.items.first?.previewHDURL?.lastPathComponent, "123456.mp4")
    }

    func testItemLocalPreviewHDHelpersRespectProvidedCacheRoot() throws {
        let cacheRoot = try makeCacheRoot()
        let expectedURL = cacheRoot
            .appendingPathComponent("videos/previewhd", isDirectory: true)
            .appendingPathComponent("777.mp4")
        try makeDirectory(expectedURL.deletingLastPathComponent())
        try Data("hd".utf8).write(to: expectedURL)

        let item = WallspaceWallpaperItem(id: "777", title: "Custom Root HD")

        XCTAssertTrue(item.hasLocalPreviewHD(cacheRoot: cacheRoot))
        XCTAssertEqual(item.localPreviewHDURL(cacheRoot: cacheRoot), expectedURL)
    }

    func testItemLocalPreviewHDHelpersReturnExistingFilePreviewHDURL() throws {
        let cacheRoot = try makeCacheRoot()
        let expectedURL = cacheRoot.appendingPathComponent("custom-video.mov")
        try Data("custom".utf8).write(to: expectedURL)

        let item = WallspaceWallpaperItem(
            id: "custom_custom-video.mov",
            title: "Custom Video",
            previewHDURL: expectedURL
        )

        XCTAssertTrue(item.hasLocalPreviewHD(cacheRoot: cacheRoot))
        XCTAssertEqual(item.localPreviewHDURL(cacheRoot: cacheRoot), expectedURL.standardizedFileURL)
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

    private func wallpaper(key: Int, title: String, duration: Int) -> [String: Any] {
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

    private func writeAPICache(at cacheRoot: URL, home: [String: Any]) throws {
        let homeData = try JSONSerialization.data(withJSONObject: home)
        let encodedHome = homeData.base64EncodedString()
        let apiCache: [String: Any] = [
            "GET_https://example.test/functions/v1/get-home-page": [
                "data": encodedHome,
                "timestamp": 1
            ]
        ]
        let cacheData = try JSONSerialization.data(withJSONObject: apiCache)
        try cacheData.write(to: cacheRoot.appendingPathComponent("api_cache.json"))
    }
}
