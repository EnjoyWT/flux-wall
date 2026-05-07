import XCTest
@testable import FluxWallApp
@testable import FluxWallCore

@MainActor
final class WallpaperCatalogStoreTests: XCTestCase {
    func testInitDoesNotStartLoadingUntilRequested() async throws {
        let loader = CountingCatalogLoader(catalogs: [sampleCatalog()])
        let prefetcher = RecordingMediaPrefetcher()
        let store = WallpaperCatalogStore(
            remoteLoader: loader,
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        await Task.yield()

        XCTAssertEqual(loader.callCount, 0)
        XCTAssertNil(store.catalog)

        store.loadIfNeeded()
        try await waitUntilLoaded(store)

        XCTAssertEqual(loader.callCount, 1)
        XCTAssertEqual(store.catalog?.heroCarousel.items.first?.id, "hero-1")
        let posterIDs = await prefetcher.recordedPosterIDs()
        XCTAssertEqual(posterIDs, ["hero-1"])
    }

    func testLoadIfNeededDoesNotRefetchLoadedCatalog() async throws {
        let loader = CountingCatalogLoader(catalogs: [sampleCatalog(), refreshedCatalog()])
        let prefetcher = RecordingMediaPrefetcher()
        let store = WallpaperCatalogStore(
            remoteLoader: loader,
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        store.loadIfNeeded()
        try await waitUntilLoaded(store)
        store.loadIfNeeded()
        await Task.yield()

        XCTAssertEqual(loader.callCount, 1)
        XCTAssertEqual(store.catalog?.heroCarousel.items.first?.id, "hero-1")
        let posterIDs = await prefetcher.recordedPosterIDs()
        XCTAssertEqual(posterIDs, ["hero-1"])
    }

    func testForceReloadRefetchesCatalog() async throws {
        let loader = CountingCatalogLoader(catalogs: [sampleCatalog(), refreshedCatalog()])
        let prefetcher = RecordingMediaPrefetcher()
        let store = WallpaperCatalogStore(
            remoteLoader: loader,
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        store.loadIfNeeded()
        try await waitUntilLoaded(store)
        store.reload(force: true)
        try await waitUntilHeroID("hero-2", store: store)

        XCTAssertEqual(loader.callCount, 2)
        XCTAssertEqual(store.catalog?.heroCarousel.items.first?.id, "hero-2")
        let posterIDs = await prefetcher.recordedPosterIDs()
        XCTAssertEqual(posterIDs, ["hero-1", "hero-2"])
    }

    private func waitUntilLoaded(_ store: WallpaperCatalogStore, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0 ..< 20 {
            if store.catalog != nil {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTFail("Store failed to load catalog", file: file, line: line)
    }

    private func waitUntilHeroID(_ heroID: String, store: WallpaperCatalogStore, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0 ..< 20 {
            if store.catalog?.heroCarousel.items.first?.id == heroID {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }

        XCTFail("Store failed to reach hero id \(heroID)", file: file, line: line)
    }

    private func sampleCatalog() -> WallspaceWallpaperCatalog {
        WallspaceWallpaperCatalog(
            cacheRoot: URL(fileURLWithPath: "/tmp"),
            heroCarousel: WallspaceWallpaperSection(title: "Hero", items: [WallspaceWallpaperItem(id: "hero-1", title: "Hero One")]),
            trending: WallspaceWallpaperSection(title: "Trending", items: []),
            editorsPick: WallspaceWallpaperSection(title: "Picks", items: []),
            custom: WallspaceWallpaperSection(title: "Custom", items: [])
        )
    }

    private func refreshedCatalog() -> WallspaceWallpaperCatalog {
        WallspaceWallpaperCatalog(
            cacheRoot: URL(fileURLWithPath: "/tmp"),
            heroCarousel: WallspaceWallpaperSection(title: "Hero", items: [WallspaceWallpaperItem(id: "hero-2", title: "Hero Two")]),
            trending: WallspaceWallpaperSection(title: "Trending", items: []),
            editorsPick: WallspaceWallpaperSection(title: "Picks", items: []),
            custom: WallspaceWallpaperSection(title: "Custom", items: [])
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

private actor RecordingMediaPrefetcher: WallspaceMediaPrefetching {
    private var posterIDs: [String] = []

    func prefetchPoster(for item: WallspaceWallpaperItem) async {
        posterIDs.append(item.id)
    }

    func prefetchPreview(for item: WallspaceWallpaperItem) async {}

    func prefetchPreviewHD(for item: WallspaceWallpaperItem) async {}

    func prefetchPosters(for items: [WallspaceWallpaperItem]) async {}

    func prefetchCatalogHomeAssets(for catalog: WallspaceWallpaperCatalog) async {}

    func recordedPosterIDs() -> [String] {
        posterIDs
    }
}

@MainActor
private final class CountingCatalogLoader: WallspaceCatalogLoading {
    private let catalogs: [WallspaceWallpaperCatalog]
    private(set) var callCount = 0

    init(catalogs: [WallspaceWallpaperCatalog]) {
        self.catalogs = catalogs
    }

    func load(forceRefresh: Bool) async throws -> WallspaceWallpaperCatalog {
        let index = min(callCount, catalogs.count - 1)
        callCount += 1
        return catalogs[index]
    }
}
