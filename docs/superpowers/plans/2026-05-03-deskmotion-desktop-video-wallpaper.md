# DeskMotion Desktop Video Wallpaper Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a minimal macOS AppKit executable that plays local MP4 files as desktop video wallpaper using long-lived desktop-level windows.

**Architecture:** A SwiftPM executable owns an AppKit app delegate, a menu bar controller, and a lightweight wallpaper engine. The engine creates one borderless desktop-level window per screen and renders local MP4s with `AVQueuePlayer`, `AVPlayerLooper`, and `AVPlayerLayer`.

**Tech Stack:** Swift 6.1, Swift Package Manager, AppKit, AVFoundation, CoreGraphics, XCTest.

---

## File Structure

- `Package.swift`: SwiftPM package definition for the library target, executable product, and tests.
- `Sources/DeskMotionApp/main.swift`: App entry point and AppKit app startup.
- `Sources/DeskMotion/AppDelegate.swift`: menu bar UI and application lifecycle.
- `Sources/DeskMotion/WallpaperEngine.swift`: screen/window/player lifecycle.
- `Sources/DeskMotion/WallpaperWindow.swift`: desktop-level `NSWindow` configuration.
- `Sources/DeskMotion/VideoLoopController.swift`: AVFoundation looping playback wrapper.
- `Sources/DeskMotion/VideoLibrary.swift`: scans Wallspace cache and custom paths for MP4 files.
- `Tests/DeskMotionTests/VideoLibraryTests.swift`: verifies MP4 scanning and sorting.

## Task 1: SwiftPM Package And Video Library

**Files:**
- Create: `Package.swift`
- Create: `Sources/DeskMotion/VideoLibrary.swift`
- Create: `Tests/DeskMotionTests/VideoLibraryTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import DeskMotion

final class VideoLibraryTests: XCTestCase {
    func testFindsMP4FilesSortedByName() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data().write(to: nested.appendingPathComponent("b.mp4"))
        try Data().write(to: root.appendingPathComponent("a.MP4"))
        try Data().write(to: root.appendingPathComponent("poster.webp"))
        defer { try? FileManager.default.removeItem(at: root) }

        let videos = VideoLibrary.videoFiles(in: root)

        XCTAssertEqual(videos.map(\.lastPathComponent), ["a.MP4", "b.mp4"])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter VideoLibraryTests/testFindsMP4FilesSortedByName`

Expected: FAIL because `Package.swift` and `VideoLibrary` do not exist yet.

- [ ] **Step 3: Write minimal package and implementation**

Create `Package.swift` with a library target named `DeskMotion`, an executable product named `DeskMotion` backed by a `DeskMotionApp` target, and a test target. Create `VideoLibrary.videoFiles(in:)` using `FileManager.enumerator`.

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter VideoLibraryTests/testFindsMP4FilesSortedByName`

Expected: PASS.

## Task 2: AVFoundation Loop Controller

**Files:**
- Create: `Sources/DeskMotion/VideoLoopController.swift`

- [ ] **Step 1: Implement focused playback wrapper**

Create a `@MainActor final class VideoLoopController` that owns `AVQueuePlayer`, `AVPlayerLooper`, and `AVPlayerLayer`. It must expose `layer`, `play()`, `pause()`, and `replaceVideo(with:)`.

- [ ] **Step 2: Build**

Run: `swift build`

Expected: PASS.

## Task 3: Desktop Window And Engine

**Files:**
- Create: `Sources/DeskMotion/WallpaperWindow.swift`
- Create: `Sources/DeskMotion/WallpaperEngine.swift`

- [ ] **Step 1: Implement window class**

Create a `WallpaperWindow` subclass that receives an `NSScreen`, creates a borderless window, sets desktop-level behavior, ignores mouse events, and exposes `updateFrame(for:)`.

- [ ] **Step 2: Implement engine**

Create `WallpaperEngine` with `start(videoURL:)`, `setVideo(_:)`, `pause()`, `resume()`, `reloadScreens()`, and `stop()`. It should keep a dictionary keyed by `NSScreen.localizedName + frame` and reuse existing window controllers when possible.

- [ ] **Step 3: Build**

Run: `swift build`

Expected: PASS.

## Task 4: App Entry And Menu Bar Controls

**Files:**
- Create: `Sources/DeskMotionApp/main.swift`
- Create: `Sources/DeskMotion/AppDelegate.swift`

- [ ] **Step 1: Implement app startup**

Create `NSApplication.shared`, set activation policy to `.accessory`, attach `AppDelegate`, and run the app.

- [ ] **Step 2: Implement menu bar controls**

Create an `NSStatusItem` with a menu containing detected videos, pause/resume, reload screens, reveal cache, and quit.

- [ ] **Step 3: Build**

Run: `swift build`

Expected: PASS.

## Task 5: Verification

**Files:**
- No new files.

- [ ] **Step 1: Run unit tests**

Run: `swift test`

Expected: PASS.

- [ ] **Step 2: Run build**

Run: `swift build`

Expected: PASS.

- [ ] **Step 3: Manual launch command**

Run: `swift run DeskMotion`

Expected: The process stays running as a menu bar app. A cached MP4 appears as the desktop wallpaper if videos exist in `/Users/sh/Library/Caches/Wallspace/videos/previewhd`.
