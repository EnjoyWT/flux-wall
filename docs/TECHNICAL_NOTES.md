# FluxWall Technical Notes

## Wallspace Reference Findings

Local inspection of `/Applications/Wallspace.app` showed these relevant signals:

- Links `AppKit`, `AVFoundation`, `CoreGraphics`, SwiftUI in the reference app, and related media frameworks.
- Contains symbols and strings for `HomeScreenWallpaperEngine`, `WallpaperManager`, `AVPlayerLayer`, `AVPlayerLooper`, `NSWorkspaceActiveSpaceDidChangeNotification`, and `NSWorkspaceScreensDidWakeNotification`.
- Contains both `setDesktopImageURL:forScreen:options:error:` and AppleScript text for setting desktop pictures through System Events.
- Keeps cached MP4 files under its own app cache tree. FluxWall mirrors this behavior under `~/Library/Caches/FluxWall/videos`.

The likely desktop-wallpaper mechanism is a static desktop background plus desktop-level video windows. FluxWall keeps the video-window part and avoids periodic static-wallpaper rewrites.

## Stability Choices

- Windows are long-lived and reused across screen reloads.
- Playback uses local files, not network streams.
- There is no timer that restarts the engine every few minutes.
- Screen and Space notifications only reapply window frame/order.
- Video switching replaces player items inside existing windows.
- Looping avoids `AVQueuePlayer` item rollover. The player asynchronously loads the asset duration and installs a boundary observer shortly before the end, then seeks back to zero before `AVPlayerLayer` can briefly display its end-state black frame.
- The app is a status-bar agent with `LSUIElement=true` in the generated bundle.
- The control center is native SwiftUI hosted from an AppKit status-bar app; no web runtime is used.
- The SwiftUI browser reads FluxWall-managed cached metadata and poster images before applying any wallpaper.

## Resource Choices

- AVFoundation handles decoding, usually through hardware acceleration for H.264.
- The video layer uses `resizeAspectFill`; no custom frame rendering loop is used.
- The app is AppKit/Swift only, with no web runtime.
- Windows are opaque with a black background to avoid transparent compositing.

## Known Limits

- The app bundle does not render on the lock screen because macOS does not show normal app windows there.
- `FluxWallSaver.saver` is retained as a screen-saver research artifact, not as the immediate lock-screen solution.
- The immediate lock-screen password prompt background is still owned by Apple's wallpaper store on macOS 15 and may remain static until the screen saver starts.
- The app does not persist per-monitor choices yet.
- The app is unsigned unless you sign the generated bundle yourself.
- The desktop runtime scans FluxWall's `previewhd` cache folder by default.
- The SwiftUI browser can preview cached FluxWall `previewhd`, `preview`, or root video files, and applies one only when the user clicks Set as Wallpaper.

## Build Guardrails

- The Xcode project is generated from [project.yml](/Users/sh/Desktop/sidework/flux-wall/project.yml). Adding new Swift files on disk is not enough if the checked-in `FluxWall.xcodeproj` is stale.
- A recent failure mode was `Cannot find type 'WallspaceRemoteCatalogLoader' in scope` even though the source file existed. The real cause was that `WallspaceRemoteCatalog.swift` and `RemoteWallpaperPreparation.swift` were not present in the stale Xcode project target graph.
- After any change that adds, removes, renames, or relocates source/resource files, regenerate the project with `xcodegen generate`.
- After regenerating, verify the same class of failure is not back with `xcodebuild -project FluxWall.xcodeproj -scheme FluxWall -configuration Debug -sdk macosx build CODE_SIGNING_ALLOWED=NO`.
- Treat project-regeneration and Xcode build verification as mandatory follow-up checks for every future file-layout change in this repo.

## Detail Preview Regression Guard

When changing `WallpaperDetailView` or the detail preview flow in [FluxWallControlRootView.swift](/Users/sh/Desktop/sidework/flux-wall/Sources/FluxWallApp/FluxWallControlRootView.swift), always check the previewhd loading regression.

- Symptom: on the detail page, while `previewhd` video is loading or waiting for first-frame display readiness, the original detail layout appears broken or covered; after the video finishes loading, the page looks normal again.
- Root cause: there were two ways to destabilize the detail surface during the loading window. First, the loading/retry preview overlay was moved out of the media layer and implemented as a full-screen `ZStack` with `Color.black.opacity(...).ignoresSafeArea()`, so it covered the detail chrome. Second, the detail background replaced the poster with `FluxWallPreviewPlayerView` as soon as a local HD URL existed, before `AVPlayerLayer.isReadyForDisplay`; the AppKit player bridge was not pinned to the exact detail canvas while it was warming up.
- Required structure: `WallpaperDetailLoadingOverlay` and `WallpaperDetailRetryOverlay` must stay attached to `detailBackground.overlay`, not as independent top-level siblings above the chrome. They must be top-aligned lightweight status overlays, not full-screen scrims. `detailBackground` must keep `PosterImageView` mounted while the HD player warms up, and the player must be sized from the detail `GeometryReader` instead of relying on its own temporary fitting size.
- Required checks after touching this page: run `swift test --filter FluxWallControlLayoutTests/testDetailPreviewOverlaysDoNotInstallFullscreenScrimsAboveDetailChrome`, `swift test --filter FluxWallControlLayoutTests/testDetailPreviewKeepsPosterMountedWhileHDPlayerWarmsUp`, `swift test --filter FluxWallControlLayoutTests/testDetailLoadingOverlayUsesTopAlignedFrameInsteadOfSpacerDrivenLayout`, `swift test --filter WallpaperDetailPreviewControllerTests`, and `swift test --filter FluxWallPreviewPlayerReadinessTests`.
