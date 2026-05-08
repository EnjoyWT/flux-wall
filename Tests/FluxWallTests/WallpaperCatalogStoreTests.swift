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

    func testStartApplyingWallpaperTracksDownloadProgressAndSelectsPreparedVideo() async throws {
        let preparedURL = try makePreparedWallpaperURL(id: "hero-1")
        let preparation = ControllableWallpaperPreparationService(resultURL: preparedURL)
        let store = WallpaperCatalogStore(
            remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
            mediaPrefetcher: RecordingMediaPrefetcher(),
            wallpaperPreparationService: preparation
        )
        let runtime = FluxWallRuntime(
            videoDirectory: FileManager.default.temporaryDirectory,
            wallpaperController: StoreFakeWallpaperController(),
            loginItemService: StoreFakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: StoreFakePowerStateMonitor()
        )
        let item = WallspaceWallpaperItem(id: "hero-1", title: "Hero One", masterURL: URL(string: "https://media.example.test/wallpaper/hero-1/master.mp4"))

        store.startApplyingWallpaper(item: item, runtime: runtime, onRuntimeAction: {})
        await preparation.pushProgress(0.42)
        try await waitUntil {
            store.isDownloadingWallpaper(item.id) &&
            ((store.wallpaperDownloadProgress[item.id] ?? 0) >= 0.42)
        }

        XCTAssertEqual(try XCTUnwrap(store.wallpaperDownloadProgress[item.id]), 0.42, accuracy: 0.001)

        await preparation.finish()
        try await waitUntil { runtime.selectedVideo == preparedURL }

        XCTAssertEqual(runtime.selectedVideo, preparedURL)
        XCTAssertFalse(store.applyingWallpaperIDs.contains(item.id))
    }

    func testCancelWallpaperDownloadClearsActiveTransfer() async throws {
        let preparedURL = try makePreparedWallpaperURL(id: "hero-2")
        let preparation = ControllableWallpaperPreparationService(resultURL: preparedURL)
        let store = WallpaperCatalogStore(
            remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
            mediaPrefetcher: RecordingMediaPrefetcher(),
            wallpaperPreparationService: preparation
        )
        let runtime = FluxWallRuntime(
            videoDirectory: FileManager.default.temporaryDirectory,
            wallpaperController: StoreFakeWallpaperController(),
            loginItemService: StoreFakeLoginItemService(status: .disabled),
            settingsStore: FluxWallSettingsStore(defaults: UserDefaults(suiteName: #function)!),
            powerMonitor: StoreFakePowerStateMonitor()
        )
        let item = WallspaceWallpaperItem(id: "hero-2", title: "Hero Two", masterURL: URL(string: "https://media.example.test/wallpaper/hero-2/master.mp4"))

        store.startApplyingWallpaper(item: item, runtime: runtime, onRuntimeAction: {})
        try await waitUntil { store.applyingWallpaperIDs.contains(item.id) }

        store.cancelWallpaperDownload(for: item.id)
        await preparation.cancel()
        try await waitUntil { !store.applyingWallpaperIDs.contains(item.id) }

        XCTAssertNil(runtime.selectedVideo)
        XCTAssertNil(store.lastApplyError)
        XCTAssertNil(store.wallpaperDownloadProgress[item.id])
        XCTAssertFalse(store.isDownloadingWallpaper(item.id))
    }

    func testPrefetchDetailAssetsReturnsTrueWhenHDAppearsAfterPrefetch() async throws {
        let cacheRoot = try makeCacheRoot()
        let prefetcher = DetailPrefetcher(cacheRoot: cacheRoot, hdIDsToCreate: ["hero-1"])
        let store = WallpaperCatalogStore(
            remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        let item = WallspaceWallpaperItem(id: "hero-1", title: "Hero One")
        let expectedHDURL = cacheRoot
            .appendingPathComponent("videos/previewhd", isDirectory: true)
            .appendingPathComponent("\(item.id).mp4")

        XCTAssertFalse(FileManager.default.fileExists(atPath: expectedHDURL.path))

        let didPrepare = await store.prefetchDetailAssets(for: item)
        let posterIDs = await prefetcher.recordedPosterIDs()
        let previewHDIDs = await prefetcher.recordedPreviewHDIDs()

        XCTAssertTrue(didPrepare)
        XCTAssertTrue(FileManager.default.fileExists(atPath: expectedHDURL.path))
        XCTAssertEqual(store.stats.previewHD, 1)
        XCTAssertEqual(posterIDs, ["hero-1"])
        XCTAssertEqual(previewHDIDs, ["hero-1"])
    }

    func testPrefetchDetailAssetsReturnsFalseWhenHDRemainsUnavailable() async throws {
        let cacheRoot = try makeCacheRoot()
        let prefetcher = DetailPrefetcher(cacheRoot: cacheRoot)
        let store = WallpaperCatalogStore(
            remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        let item = WallspaceWallpaperItem(id: "hero-2", title: "Hero Two")
        let expectedHDURL = cacheRoot
            .appendingPathComponent("videos/previewhd", isDirectory: true)
            .appendingPathComponent("\(item.id).mp4")
        let didPrepare = await store.prefetchDetailAssets(for: item)
        let posterIDs = await prefetcher.recordedPosterIDs()
        let previewHDIDs = await prefetcher.recordedPreviewHDIDs()

        XCTAssertFalse(didPrepare)
        XCTAssertFalse(FileManager.default.fileExists(atPath: expectedHDURL.path))
        XCTAssertEqual(store.stats.previewHD, 0)
        XCTAssertEqual(posterIDs, ["hero-2"])
        XCTAssertEqual(previewHDIDs, ["hero-2"])
    }

    func testPrefetchDetailAssetsSkipsHDDownloadForExistingFilePreviewHDURL() async throws {
        let cacheRoot = try makeCacheRoot()
        let customVideoURL = cacheRoot.appendingPathComponent("custom-video.mov")
        try Data("custom".utf8).write(to: customVideoURL)
        let prefetcher = DetailPrefetcher(cacheRoot: cacheRoot)
        let store = WallpaperCatalogStore(
            remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
            cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: cacheRoot, customItemsProvider: { [] }),
            mediaPrefetcher: prefetcher
        )

        let item = WallspaceWallpaperItem(
            id: "custom_custom-video.mov",
            title: "Custom Video",
            posterURL: nil,
            previewHDURL: customVideoURL
        )

        let didPrepare = await store.prefetchDetailAssets(for: item)
        let posterIDs = await prefetcher.recordedPosterIDs()
        let previewHDIDs = await prefetcher.recordedPreviewHDIDs()

        XCTAssertTrue(didPrepare)
        XCTAssertEqual(posterIDs, ["custom_custom-video.mov"])
        XCTAssertTrue(previewHDIDs.isEmpty)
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

    private func waitUntil(
        timeoutMS: UInt64 = 500,
        file: StaticString = #filePath,
        line: UInt = #line,
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let iterations = Int(timeoutMS / 10)
        for _ in 0 ..< iterations {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition not met within timeout", file: file, line: line)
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

    private func makePreparedWallpaperURL(id: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = root.appendingPathComponent("Wallpapers/\(id).mp4")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("prepared".utf8).write(to: url)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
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

private actor ControllableWallpaperPreparationService: WallpaperPreparing {
    private enum State {
        case waiting
        case finished
        case cancelled
    }

    private let resultURL: URL
    private var progressHandler: (@Sendable (Double) -> Void)?
    private var state: State = .waiting
    private var continuation: CheckedContinuation<URL, Error>?

    init(resultURL: URL) {
        self.resultURL = resultURL
    }

    func prepareVideo(
        for item: WallspaceWallpaperItem,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> URL {
        self.progressHandler = onProgress
        if case .finished = state {
            onProgress?(1)
            return resultURL
        }
        if case .cancelled = state {
            throw CancellationError()
        }

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
        }
    }

    func pushProgress(_ value: Double) {
        progressHandler?(value)
    }

    func finish() {
        state = .finished
        progressHandler?(1)
        continuation?.resume(returning: resultURL)
        continuation = nil
    }

    func cancel() {
        state = .cancelled
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }
}

private actor DetailPrefetcher: WallspaceMediaPrefetching {
    private let cacheRoot: URL
    private let hdIDsToCreate: Set<String>
    private var posterIDs: [String] = []
    private var previewHDIDs: [String] = []

    init(cacheRoot: URL, hdIDsToCreate: Set<String> = []) {
        self.cacheRoot = cacheRoot
        self.hdIDsToCreate = hdIDsToCreate
    }

    func prefetchPoster(for item: WallspaceWallpaperItem) async {
        posterIDs.append(item.id)
    }

    func prefetchPreview(for item: WallspaceWallpaperItem) async {}

    func prefetchPreviewHD(for item: WallspaceWallpaperItem) async {
        previewHDIDs.append(item.id)
        guard hdIDsToCreate.contains(item.id) else {
            return
        }

        let destinationURL = cacheRoot
            .appendingPathComponent("videos/previewhd", isDirectory: true)
            .appendingPathComponent("\(item.id).mp4")
        try? FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? Data("hd".utf8).write(to: destinationURL)
    }

    func prefetchPosters(for items: [WallspaceWallpaperItem]) async {}

    func prefetchCatalogHomeAssets(for catalog: WallspaceWallpaperCatalog) async {}

    func recordedPosterIDs() -> [String] {
        posterIDs
    }

    func recordedPreviewHDIDs() -> [String] {
        previewHDIDs
    }
}

@MainActor
private final class StoreFakeWallpaperController: WallpaperControlling {
    func start(videoURL: URL) {}
    func setVideo(_ videoURL: URL) {}
    func setPlaybackRate(_ rate: Float) {}
    func pause() {}
    func resume() {}
    func reloadScreens() {}
    func stop() {}
}

private final class StoreFakeLoginItemService: LoginItemServicing {
    var status: LoginItemStatus

    init(status: LoginItemStatus) {
        self.status = status
    }

    func setEnabled(_ enabled: Bool) throws {
        status = enabled ? .enabled : .disabled
    }
}

@MainActor
private final class StoreFakePowerStateMonitor: PowerStateMonitoring {
    var currentState: PowerState = PowerState(isLowPowerModeEnabled: false, batteryLevel: nil)
    var onChange: ((PowerState) -> Void)?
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
