# FluxWall Technical Notes

## Wallspace Reference Findings

Local inspection of `/Applications/Wallspace.app` showed these relevant signals:

- Links `AppKit`, `AVFoundation`, `CoreGraphics`, SwiftUI in the reference app, and related media frameworks.
- Contains symbols and strings for `HomeScreenWallpaperEngine`, `WallpaperManager`, `AVPlayerLayer`, `AVPlayerLooper`, `NSWorkspaceActiveSpaceDidChangeNotification`, and `NSWorkspaceScreensDidWakeNotification`.
- Contains both `setDesktopImageURL:forScreen:options:error:` and AppleScript text for setting desktop pictures through System Events.
- Keeps cached MP4 files under `~/Library/Caches/Wallspace/videos`.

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
- The SwiftUI browser reads local Wallspace cache metadata and poster images before applying any wallpaper.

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
- The desktop runtime still scans the Wallspace `previewhd` cache folder by default.
- The SwiftUI browser can preview cached Wallspace `previewhd`, `preview`, or root video files, and applies one only when the user clicks Set as Wallpaper.
