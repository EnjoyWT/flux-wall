# Flux Wall Home API Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the Home page cache-backed data source with the real Wallspace home API and let users download and apply a remote wallpaper from the detail page.

**Architecture:** Keep the existing SwiftUI Home and detail UI, add a dedicated API layer and a remote catalog mapper in `FluxWallCore`, then add an app-side download/apply coordinator that prepares a local MP4 before calling the existing runtime wallpaper engine.

**Tech Stack:** Swift 6, SwiftUI, Foundation `URLSession`, AppKit, XCTest

---

### Task 1: Add remote catalog tests

**Files:**
- Create: `Tests/FluxWallTests/WallspaceRemoteCatalogLoaderTests.swift`
- Modify: `Sources/FluxWallCore/WallspaceWallpaperCatalog.swift`

- [ ] **Step 1: Write the failing test**

```swift
func testLoadsHomeSectionsFromRemoteAPIResponse() async throws
func testBuildsRemoteMediaURLsFromWallpaperKey() async throws
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter WallspaceRemoteCatalogLoaderTests`
Expected: FAIL because the remote loader types do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```swift
public protocol WallspaceHomeCatalogLoading {
    @MainActor
    func load() async throws -> WallspaceWallpaperCatalog
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter WallspaceRemoteCatalogLoaderTests`
Expected: PASS

### Task 2: Add remote wallpaper preparation tests

**Files:**
- Create: `Tests/FluxWallTests/RemoteWallpaperPreparationTests.swift`
- Create: `Sources/FluxWallCore/RemoteWallpaperPreparation.swift`

- [ ] **Step 1: Write the failing test**

```swift
func testReturnsExistingPreparedVideoWithoutDownloading() async throws
func testDownloadsPreviewHDVideoIntoWallspaceCache() async throws
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter RemoteWallpaperPreparationTests`
Expected: FAIL because the preparation service does not exist yet.

- [ ] **Step 3: Write minimal implementation**

```swift
public struct PreparedWallpaper {
    public let localVideoURL: URL
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter RemoteWallpaperPreparationTests`
Expected: PASS

### Task 3: Wire the app to async loading and apply flow

**Files:**
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`
- Modify: `Sources/FluxWallApp/FluxWallControlWindowController.swift`

- [ ] **Step 1: Write the failing test**

```swift
// Cover the app-side state transitions through core tests and build verification.
```

- [ ] **Step 2: Run verification to confirm missing behavior**

Run: `swift test --filter 'WallspaceRemoteCatalogLoaderTests|RemoteWallpaperPreparationTests'`
Expected: PASS in core, while the app still does not compile until wiring is added.

- [ ] **Step 3: Write minimal implementation**

```swift
@Published private(set) var isLoading = false
@Published private(set) var applyInFlightIDs: Set<String> = []
```

- [ ] **Step 4: Run build and tests**

Run: `swift test`
Expected: PASS

### Task 4: Verify end-to-end integration

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update docs for the live API-backed Home page**

```markdown
Home now reads the real Wallspace API instead of `api_cache.json`.
```

- [ ] **Step 2: Run full verification**

Run: `swift test`
Expected: PASS
