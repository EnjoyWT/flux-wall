# True HD Detail Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the detail page play only local HD previews, keep the poster visible while HD is loading, show an inline retry state on HD failure, and dismiss loading only after the HD player is ready for display.

**Architecture:** Add a small detail-preview controller in `FluxWallApp` that owns the strict HD state machine, then wire `WallpaperDetailView` to render from that state instead of generic preview fallback helpers. Keep `WallspaceMediaPrefetchService` responsible for downloading into `videos/previewhd`, let `WallpaperCatalogStore` report whether HD is available after prefetch, and tighten `FluxWallPreviewPlayerView` so its callback fires only after both player-item readiness and layer display readiness are satisfied.

**Tech Stack:** Swift 6.1, SwiftUI, AppKit `NSViewRepresentable`, AVFoundation, XCTest, Swift Package Manager

---

## File Structure

- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`
  - Replace detail-page boolean state with controller-driven rendering.
  - Remove strict-detail playback from the generic `PreviewOrPosterView` path.
  - Add inline failure overlay with `Retry`.
- Add: `Sources/FluxWallApp/WallpaperDetailPreviewController.swift`
  - Own the detail preview state machine and retry flow.
- Modify: `Sources/FluxWallApp/FluxWallPreviewPlayerView.swift`
  - Gate the ready callback on both item readiness and `AVPlayerLayer.isReadyForDisplay`.
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`
  - Change `prefetchDetailAssets(for:)` to return a success flag for detail-only HD preparation.
- Add: `Tests/FluxWallTests/WallpaperDetailPreviewControllerTests.swift`
  - Behavioral tests for success, failure, and retry.
- Add: `Tests/FluxWallTests/FluxWallPreviewPlayerReadinessTests.swift`
  - Tests for the display-readiness gate and source-level wiring.
- Modify: `Tests/FluxWallTests/WallpaperCatalogStoreTests.swift`
  - Verify `prefetchDetailAssets(for:)` reports HD success/failure correctly.
- Modify: `Tests/FluxWallTests/FluxWallControlLayoutTests.swift`
  - Lock the detail view onto strict local-HD playback and retry overlay content.

### Task 1: Make Detail HD Prefetch Return a Result

**Files:**
- Modify: `Tests/FluxWallTests/WallpaperCatalogStoreTests.swift`
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift:156-160`

- [ ] **Step 1: Write the failing tests for detail HD availability reporting**

```swift
@MainActor
func testPrefetchDetailAssetsReturnsTrueWhenHDAppearsAfterPrefetch() async throws {
    let availability = DetailHDAvailabilityBox()
    let prefetcher = DetailPrefetcher {
        availability.availableIDs.insert("hero-1")
    }
    let store = WallpaperCatalogStore(
        remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
        cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
        mediaPrefetcher: prefetcher,
        previewHDAvailability: { item in
            availability.availableIDs.contains(item.id)
        }
    )

    let item = WallspaceWallpaperItem(id: "hero-1", title: "Hero One")
    let didPrepare = await store.prefetchDetailAssets(for: item)

    XCTAssertTrue(didPrepare)
}

@MainActor
func testPrefetchDetailAssetsReturnsFalseWhenHDRemainsUnavailable() async throws {
    let availability = DetailHDAvailabilityBox()
    let prefetcher = DetailPrefetcher()
    let store = WallpaperCatalogStore(
        remoteLoader: CountingCatalogLoader(catalogs: [sampleCatalog()]),
        cacheInspector: WallspaceCacheCatalogLoader(cacheRoot: try makeCacheRoot(), customItemsProvider: { [] }),
        mediaPrefetcher: prefetcher,
        previewHDAvailability: { item in
            availability.availableIDs.contains(item.id)
        }
    )

    let item = WallspaceWallpaperItem(id: "hero-2", title: "Hero Two")
    let didPrepare = await store.prefetchDetailAssets(for: item)

    XCTAssertFalse(didPrepare)
}

@MainActor
private final class DetailHDAvailabilityBox {
    var availableIDs: Set<String> = []
}

private actor DetailPrefetcher: WallspaceMediaPrefetching {
    private let onPrefetchHD: @MainActor () -> Void

    init(onPrefetchHD: @escaping @MainActor () -> Void = {}) {
        self.onPrefetchHD = onPrefetchHD
    }

    func prefetchPoster(for item: WallspaceWallpaperItem) async {}
    func prefetchPreview(for item: WallspaceWallpaperItem) async {}
    func prefetchPreviewHD(for item: WallspaceWallpaperItem) async {
        await onPrefetchHD()
    }
    func prefetchPosters(for items: [WallspaceWallpaperItem]) async {}
    func prefetchCatalogHomeAssets(for catalog: WallspaceWallpaperCatalog) async {}
}
```

- [ ] **Step 2: Run the store tests to verify they fail**

Run: `swift test --filter WallpaperCatalogStoreTests/testPrefetchDetailAssetsReturns`

Expected: FAIL because `WallpaperCatalogStore` does not accept `previewHDAvailability` and `prefetchDetailAssets(for:)` returns `Void`.

- [ ] **Step 3: Write the minimal store implementation**

```swift
@MainActor
final class WallpaperCatalogStore: ObservableObject {
    private let previewHDAvailability: @Sendable (WallspaceWallpaperItem) -> Bool

    init(
        remoteLoader: any WallspaceCatalogLoading = WallspaceRemoteCatalogLoader(),
        cacheInspector: WallspaceCacheCatalogLoader = WallspaceCacheCatalogLoader(),
        mediaPrefetcher: any WallspaceMediaPrefetching = WallspaceMediaPrefetchService(),
        wallpaperPreparationService: any WallpaperPreparing = RemoteWallpaperPreparationService(),
        previewHDAvailability: @escaping @Sendable (WallspaceWallpaperItem) -> Bool = { item in
            item.hasLocalPreviewHD
        }
    ) {
        self.remoteLoader = remoteLoader
        self.cacheInspector = cacheInspector
        self.mediaPrefetcher = mediaPrefetcher
        self.wallpaperPreparationService = wallpaperPreparationService
        self.previewHDAvailability = previewHDAvailability
    }

    func prefetchDetailAssets(for item: WallspaceWallpaperItem) async -> Bool {
        await mediaPrefetcher.prefetchPoster(for: item)
        await mediaPrefetcher.prefetchPreviewHD(for: item)
        refreshStats()
        return previewHDAvailability(item)
    }
}
```

- [ ] **Step 4: Run the store tests to verify they pass**

Run: `swift test --filter WallpaperCatalogStoreTests/testPrefetchDetailAssetsReturns`

Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Tests/FluxWallTests/WallpaperCatalogStoreTests.swift Sources/FluxWallApp/FluxWallControlRootView.swift
git commit -m "test: expose detail hd prefetch result"
```

### Task 2: Add a Testable Detail Preview State Machine

**Files:**
- Add: `Tests/FluxWallTests/WallpaperDetailPreviewControllerTests.swift`
- Add: `Sources/FluxWallApp/WallpaperDetailPreviewController.swift`

- [ ] **Step 1: Write the failing controller tests**

```swift
import XCTest
@testable import FluxWallApp
@testable import FluxWallCore

@MainActor
final class WallpaperDetailPreviewControllerTests: XCTestCase {
    func testLoadFailureLeavesPosterAndShowsRetryState() async {
        let controller = WallpaperDetailPreviewController(
            item: WallspaceWallpaperItem(id: "hero-1", title: "Hero One"),
            resolveLocalHDURL: { _ in nil },
            prepareHD: { _ in false }
        )

        await controller.load()

        XCTAssertEqual(controller.state, .failed(message: "HD preview download failed"))
        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    func testLoadSuccessKeepsLoadingVisibleUntilDisplayReady() async {
        let url = URL(fileURLWithPath: "/tmp/hero-2.mp4")
        var isPrepared = false
        let controller = WallpaperDetailPreviewController(
            item: WallspaceWallpaperItem(id: "hero-2", title: "Hero Two"),
            resolveLocalHDURL: { _ in isPrepared ? url : nil },
            prepareHD: { _ in
                isPrepared = true
                return true
            }
        )

        await controller.load()

        XCTAssertEqual(controller.state, .playingHD(url))
        XCTAssertTrue(controller.isLoadingOverlayVisible)

        controller.markDisplayReady()

        XCTAssertFalse(controller.isLoadingOverlayVisible)
    }

    func testRetryRestartsLoadingAndAttemptsDownloadAgain() async {
        let url = URL(fileURLWithPath: "/tmp/hero-3.mp4")
        var attempts = 0
        let controller = WallpaperDetailPreviewController(
            item: WallspaceWallpaperItem(id: "hero-3", title: "Hero Three"),
            resolveLocalHDURL: { _ in attempts >= 2 ? url : nil },
            prepareHD: { _ in
                attempts += 1
                return attempts >= 2
            }
        )

        await controller.load()
        XCTAssertEqual(controller.state, .failed(message: "HD preview download failed"))

        await controller.retry()

        XCTAssertEqual(controller.state, .playingHD(url))
        XCTAssertTrue(controller.isLoadingOverlayVisible)
        XCTAssertEqual(attempts, 2)
    }
}
```

- [ ] **Step 2: Run the controller tests to verify they fail**

Run: `swift test --filter WallpaperDetailPreviewControllerTests`

Expected: FAIL because `WallpaperDetailPreviewController` does not exist.

- [ ] **Step 3: Write the minimal controller implementation**

```swift
import Foundation
import FluxWallCore

enum WallpaperDetailPreviewState: Equatable {
    case poster
    case loadingHD
    case playingHD(URL)
    case failed(message: String)
}

@MainActor
final class WallpaperDetailPreviewController: ObservableObject {
    @Published private(set) var state: WallpaperDetailPreviewState = .poster
    @Published private(set) var isLoadingOverlayVisible = false

    private let item: WallspaceWallpaperItem
    private let resolveLocalHDURL: @Sendable (WallspaceWallpaperItem) -> URL?
    private let prepareHD: @Sendable (WallspaceWallpaperItem) async -> Bool
    private let failureMessage = "HD preview download failed"

    init(
        item: WallspaceWallpaperItem,
        resolveLocalHDURL: @escaping @Sendable (WallspaceWallpaperItem) -> URL? = { $0.localPreviewHDURL },
        prepareHD: @escaping @Sendable (WallspaceWallpaperItem) async -> Bool
    ) {
        self.item = item
        self.resolveLocalHDURL = resolveLocalHDURL
        self.prepareHD = prepareHD
    }

    func load() async {
        await prepareOrFail()
    }

    func retry() async {
        await prepareOrFail()
    }

    func markDisplayReady() {
        if case .playingHD = state {
            isLoadingOverlayVisible = false
        }
    }

    private func prepareOrFail() async {
        if let localHD = resolveLocalHDURL(item) {
            state = .playingHD(localHD)
            isLoadingOverlayVisible = true
            return
        }

        state = .loadingHD
        isLoadingOverlayVisible = true

        let didPrepare = await prepareHD(item)
        guard didPrepare, let localHD = resolveLocalHDURL(item) else {
            state = .failed(message: failureMessage)
            isLoadingOverlayVisible = false
            return
        }

        state = .playingHD(localHD)
        isLoadingOverlayVisible = true
    }
}
```

- [ ] **Step 4: Run the controller tests to verify they pass**

Run: `swift test --filter WallpaperDetailPreviewControllerTests`

Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/FluxWallApp/WallpaperDetailPreviewController.swift Tests/FluxWallTests/WallpaperDetailPreviewControllerTests.swift
git commit -m "feat: add detail hd preview state machine"
```

### Task 3: Wire the Detail View to Strict Local-HD Rendering

**Files:**
- Modify: `Tests/FluxWallTests/FluxWallControlLayoutTests.swift`
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`

- [ ] **Step 1: Write the failing detail-layout tests**

```swift
func testDetailViewUsesDedicatedPreviewControllerAndRetryOverlay() throws {
    let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

    XCTAssertTrue(source.contains("@StateObject private var previewController"))
    XCTAssertTrue(source.contains("Button(\"Retry\")"))
    XCTAssertTrue(source.contains("case .failed(let message)"))
}

func testDetailViewDoesNotUseGenericPreviewFallbackForHDPlayback() throws {
    let source = try String(contentsOf: fluxWallControlRootViewSourceURL(), encoding: .utf8)

    XCTAssertFalse(source.contains("isLocalPreviewReady = true // 允许降级播放"))
    XCTAssertFalse(source.contains("item.resolvedPlayablePreviewURL(preferHD: true)"))
    XCTAssertTrue(source.contains("case .playingHD(let url)"))
    XCTAssertTrue(source.contains("FluxWallPreviewPlayerView(url: url"))
}
```

- [ ] **Step 2: Run the layout tests to verify they fail**

Run: `swift test --filter FluxWallControlLayoutTests/testDetailView`

Expected: FAIL because the detail view still uses `isLoading`, `isLocalPreviewReady`, and the generic `PreviewOrPosterView`.

- [ ] **Step 3: Write the minimal detail-view implementation**

```swift
private struct WallpaperDetailView: View {
    let item: WallspaceWallpaperItem
    @ObservedObject var runtime: FluxWallRuntime
    @ObservedObject var catalogStore: WallpaperCatalogStore
    @ObservedObject var favoritesStore: FavoriteWallpaperStore
    let onBack: () -> Void
    let onRuntimeAction: () -> Void

    @StateObject private var previewController: WallpaperDetailPreviewController
    @State private var isApplyHovered = false

    init(
        item: WallspaceWallpaperItem,
        runtime: FluxWallRuntime,
        catalogStore: WallpaperCatalogStore,
        favoritesStore: FavoriteWallpaperStore,
        onBack: @escaping () -> Void,
        onRuntimeAction: @escaping () -> Void
    ) {
        self.item = item
        self.runtime = runtime
        self.catalogStore = catalogStore
        self.favoritesStore = favoritesStore
        self.onBack = onBack
        self.onRuntimeAction = onRuntimeAction
        _previewController = StateObject(
            wrappedValue: WallpaperDetailPreviewController(
                item: item,
                prepareHD: { item in
                    await catalogStore.prefetchDetailAssets(for: item)
                }
            )
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(white: 0.12).ignoresSafeArea()

            detailBackground
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

            overlayState

            detailChrome
        }
        .task(id: item.id) {
            await previewController.load()
        }
    }

    @ViewBuilder
    private var detailBackground: some View {
        switch previewController.state {
        case .playingHD(let url):
            FluxWallPreviewPlayerView(url: url, isPlaying: true) {
                previewController.markDisplayReady()
            }
        case .poster, .loadingHD, .failed:
            PosterImageView(url: item.resolvedPosterURL())
        }
    }

    @ViewBuilder
    private var overlayState: some View {
        if previewController.isLoadingOverlayVisible {
            DetailLoadingOverlay()
        } else if case .failed(let message) = previewController.state {
            DetailRetryOverlay(message: message) {
                Task {
                    await previewController.retry()
                }
            }
        }
    }

    private var detailChrome: some View {
        VStack {
            detailBar
                .frame(maxWidth: .infinity)
                .padding(FluxWallVisualDesign.padding)

            Spacer()

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 32, weight: .bold))
                    MetadataLine(item: item)
                    if let lastApplyError = catalogStore.lastApplyError {
                        Text(lastApplyError)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .padding(.top, 4)
                    }
                }

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(FluxWallVisualDesign.padding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DetailLoadingOverlay: View {
    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.small)

            Text("Preparing high-quality preview...")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.05))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 96)
    }
}

private struct DetailRetryOverlay: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.86))

            Button("Retry", action: retry)
                .buttonStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.08))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.18), lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 96)
    }
}
```

- [ ] **Step 4: Run the layout tests to verify they pass**

Run: `swift test --filter FluxWallControlLayoutTests/testDetailView`

Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Sources/FluxWallApp/FluxWallControlRootView.swift Tests/FluxWallTests/FluxWallControlLayoutTests.swift
git commit -m "feat: enforce strict hd detail preview ui"
```

### Task 4: Delay Ready Callback Until the Player Layer Can Display

**Files:**
- Add: `Tests/FluxWallTests/FluxWallPreviewPlayerReadinessTests.swift`
- Modify: `Sources/FluxWallApp/FluxWallPreviewPlayerView.swift`

- [ ] **Step 1: Write the failing readiness tests**

```swift
import XCTest
@testable import FluxWallApp

final class FluxWallPreviewPlayerReadinessTests: XCTestCase {
    func testDisplayReadyGateRequiresItemAndLayerReadiness() {
        var gate = FluxWallPreviewPlayerView.DisplayReadyGate()

        XCTAssertFalse(gate.markItemReady())
        XCTAssertTrue(gate.markLayerReady())
    }

    func testPreviewPlayerObservesLayerDisplayReadinessInSource() throws {
        let source = try String(contentsOf: previewPlayerSourceURL(), encoding: .utf8)

        XCTAssertTrue(source.contains("observe(\\.isReadyForDisplay"))
        XCTAssertTrue(source.contains("DisplayReadyGate"))
    }

    private func previewPlayerSourceURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/FluxWallApp/FluxWallPreviewPlayerView.swift")
    }
}
```

- [ ] **Step 2: Run the readiness tests to verify they fail**

Run: `swift test --filter FluxWallPreviewPlayerReadinessTests`

Expected: FAIL because there is no `DisplayReadyGate` and the player file only observes `AVPlayerItem.status`.

- [ ] **Step 3: Write the minimal readiness implementation**

```swift
struct FluxWallPreviewPlayerView: NSViewRepresentable {
    struct DisplayReadyGate {
        private var itemReady = false
        private var layerReady = false

        mutating func reset() {
            itemReady = false
            layerReady = false
        }

        mutating func markItemReady() -> Bool {
            itemReady = true
            return itemReady && layerReady
        }

        mutating func markLayerReady() -> Bool {
            layerReady = true
            return itemReady && layerReady
        }
    }

    @MainActor
    final class Coordinator {
        private var statusObserver: NSKeyValueObservation?
        private var displayObserver: NSKeyValueObservation?
        private var readyGate = DisplayReadyGate()
        private var didNotifyReady = false

        func play(url: URL, isPlaying: Bool, in view: PlayerContainerView) {
            if currentURL != url {
                currentURL = url
                readyGate.reset()
                didNotifyReady = false
                statusObserver?.invalidate()
                displayObserver?.invalidate()

                let item = AVPlayerItem(asset: asset)
                statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
                    guard item.status == .readyToPlay else { return }
                    Task { @MainActor in
                        self?.notifyIfReady(itemReady: true, layerReady: false)
                    }
                }

                displayObserver = view.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak self] layer, _ in
                    guard layer.isReadyForDisplay else { return }
                    Task { @MainActor in
                        self?.notifyIfReady(itemReady: false, layerReady: true)
                    }
                }
            }
        }

        private func notifyIfReady(itemReady: Bool, layerReady: Bool) {
            if itemReady, readyGate.markItemReady(), !didNotifyReady {
                didNotifyReady = true
                onReady?()
            }

            if layerReady, readyGate.markLayerReady(), !didNotifyReady {
                didNotifyReady = true
                onReady?()
            }
        }
    }
}
```

- [ ] **Step 4: Run the readiness tests to verify they pass**

Run: `swift test --filter FluxWallPreviewPlayerReadinessTests`

Expected: PASS

- [ ] **Step 5: Run the focused regression suite**

Run: `swift test --filter 'WallpaperCatalogStoreTests|WallpaperDetailPreviewControllerTests|FluxWallControlLayoutTests|FluxWallPreviewPlayerReadinessTests|WallspaceMediaPrefetchServiceTests'`

Expected: PASS for all selected tests

- [ ] **Step 6: Commit**

```bash
git add Sources/FluxWallApp/FluxWallPreviewPlayerView.swift Tests/FluxWallTests/FluxWallPreviewPlayerReadinessTests.swift
git add Sources/FluxWallApp/FluxWallControlRootView.swift Tests/FluxWallTests/FluxWallControlLayoutTests.swift
git add Sources/FluxWallApp/WallpaperDetailPreviewController.swift Tests/FluxWallTests/WallpaperDetailPreviewControllerTests.swift
git add Tests/FluxWallTests/WallpaperCatalogStoreTests.swift
git commit -m "feat: finish true hd detail preview flow"
```
