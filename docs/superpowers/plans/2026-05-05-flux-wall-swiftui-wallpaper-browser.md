# Flux Wall SwiftUI Wallpaper Browser Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the AppKit control center with a modern, simple SwiftUI glass-style wallpaper browser backed by the local Wallspace cache.

**Architecture:** Put cache parsing, preview resolution, and favorites persistence in `FluxWallCore` so tests can cover the product data flow. Keep AppKit only as the status-bar app and `NSHostingController` window shell. Build SwiftUI Home, Library, Detail, and Settings surfaces in `FluxWallApp`, and call `FluxWallRuntime.selectVideo(_:)` only from the detail page's Set as Wallpaper action.

**Tech Stack:** Swift 6.1, SwiftUI, AppKit, AVFoundation, Combine, XCTest, `UserDefaults`.

---

### Task 1: Wallspace Cache Data Layer

**Files:**
- Create: `Sources/FluxWallCore/WallspaceWallpaperCatalog.swift`
- Test: `Tests/FluxWallTests/WallspaceWallpaperCatalogTests.swift`

- [ ] **Step 1: Write failing tests**

Create tests that build a temporary Wallspace-style cache with `api_cache.json`, posters, and preview videos. Cover base64 cached home decoding, section construction, preview preference, and fallback from malformed JSON.

- [ ] **Step 2: Verify tests fail**

Run: `swift test --filter WallspaceWallpaperCatalogTests`

Expected: compilation fails because `WallspaceWallpaperCatalog` and related model types do not exist.

- [ ] **Step 3: Implement data layer**

Add public types:

- `WallspaceWallpaperItem`
- `WallspaceWallpaperSection`
- `WallspaceWallpaperCatalog`
- `WallspaceCacheCatalogLoader`

`WallspaceCacheCatalogLoader` reads `api_cache.json`, decodes base64 `data` for the cached `get-home-page` response, builds `heroCarousel`, `trending`, and `editorsPick`, resolves `previewHDURL` before `previewURL`, and assigns poster URLs by exact key when possible or by stable poster pool fallback.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --filter WallspaceWallpaperCatalogTests`

Expected: all catalog tests pass.

### Task 2: Favorites Store

**Files:**
- Create: `Sources/FluxWallCore/FavoriteWallpaperStore.swift`
- Test: `Tests/FluxWallTests/FavoriteWallpaperStoreTests.swift`

- [ ] **Step 1: Write failing tests**

Create tests for toggling favorite ids, preserving insertion order, reloading from `UserDefaults`, and filtering Library items from a catalog.

- [ ] **Step 2: Verify tests fail**

Run: `swift test --filter FavoriteWallpaperStoreTests`

Expected: compilation fails because `FavoriteWallpaperStore` does not exist.

- [ ] **Step 3: Implement favorites store**

Add an `@MainActor ObservableObject` store with `@Published private(set) var favoriteIDs: [String]`, `toggle(_:)`, `contains(_:)`, and `favoriteItems(from:)`. Persist ids to a configurable `UserDefaults` key.

- [ ] **Step 4: Verify tests pass**

Run: `swift test --filter FavoriteWallpaperStoreTests`

Expected: all favorite tests pass.

### Task 3: SwiftUI Window Shell

**Files:**
- Replace: `Sources/FluxWallApp/FluxWallControlWindowController.swift`
- Create: `Sources/FluxWallApp/FluxWallControlRootView.swift`
- Create: `Sources/FluxWallApp/FluxWallPreviewPlayerView.swift`

- [ ] **Step 1: Replace AppKit-rendered content with hosting shell**

`FluxWallControlWindowController` should create the same kind of persistent `NSWindow`, then set `contentViewController` to `NSHostingController(rootView: FluxWallControlRootView(...))`.

- [ ] **Step 2: Add looping preview bridge**

Add `FluxWallPreviewPlayerView`, an `NSViewRepresentable` backed by `AVPlayerLayer`, with muted looping playback and cleanup on dismantle.

- [ ] **Step 3: Build app**

Run: `swift build`

Expected: compile succeeds with the hosted SwiftUI root view.

### Task 4: Home, Library, Detail, and Settings UI

**Files:**
- Modify: `Sources/FluxWallApp/FluxWallControlRootView.swift`

- [ ] **Step 1: Implement root navigation**

Use a compact sidebar or tab-style navigation for `Home`, `Library`, and `Settings`. Remove `Lock`.

- [ ] **Step 2: Implement Home**

Show a glass-style featured area with the active item looping preview video if available. Show poster-card sections for `trending` and `editorsPick`. Cards include favorite buttons and open shared detail.

- [ ] **Step 3: Implement Library**

Show only `FavoriteWallpaperStore.favoriteItems(from:)`. Use poster images and metadata. Show an empty saved-collection state when there are no favorites.

- [ ] **Step 4: Implement shared Detail**

Show a large looping preview when available, poster fallback when unavailable, metadata, favorite toggle, and a `Set as Wallpaper` button. Only this button calls `runtime.selectVideo(_:)`.

- [ ] **Step 5: Implement Settings**

Show Wallspace cache path, poster/video counts, Start on Login toggle, reload/rescan controls, and runtime errors.

- [ ] **Step 6: Build app**

Run: `swift build`

Expected: compile succeeds.

### Task 5: Verification and Polish

**Files:**
- Modify as needed: `README.md`
- Modify as needed: `docs/TECHNICAL_NOTES.md`

- [ ] **Step 1: Run focused tests**

Run: `swift test --filter WallspaceWallpaperCatalogTests && swift test --filter FavoriteWallpaperStoreTests`

Expected: focused tests pass.

- [ ] **Step 2: Run full tests**

Run: `swift test`

Expected: all tests pass.

- [ ] **Step 3: Build release**

Run: `swift build -c release`

Expected: release build succeeds.

- [ ] **Step 4: Update docs if commands or behavior changed**

Keep docs concise: note that the control center is SwiftUI and uses Wallspace cache posters/favorites.

- [ ] **Step 5: Review diff**

Run: `git diff --stat` and `git diff --check`

Expected: no whitespace errors and only scoped changes.
