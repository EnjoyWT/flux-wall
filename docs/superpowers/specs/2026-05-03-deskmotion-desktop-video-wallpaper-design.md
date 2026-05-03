# DeskMotion Desktop Video Wallpaper Design

## Scope

DeskMotion is a learning-oriented macOS desktop video wallpaper app. The first version only targets the desktop, not the lock screen. It verifies the core Wallspace-style technique with a smaller and more stable implementation: long-lived AppKit desktop windows render local MP4 files through AVFoundation.

The app will use cached Wallspace videos for validation, especially files under:

`/Users/sh/Library/Caches/Wallspace/videos/previewhd`

## Goals

- Stable desktop video playback with no periodic screen flash.
- Low CPU and memory use by relying on AVFoundation hardware decoding.
- Small codebase that makes the technique easy to study.
- No network service, account system, StoreKit, Sparkle, or lock-screen integration.

## Reference Findings

Wallspace links AppKit, AVFoundation, CoreGraphics, and SwiftUI. Its binary contains references to `HomeScreenWallpaperEngine`, `AVPlayerLayer`, `AVPlayerLooper`, `NSWorkspaceActiveSpaceDidChangeNotification`, `setDesktopImageURL:forScreen:options:error:`, and an AppleScript path that sets desktop pictures through System Events.

The likely desktop technique is:

1. Set or preserve a static desktop image.
2. Create one desktop-level window per screen.
3. Render an `AVPlayerLayer` inside each window.
4. Reapply or rebuild on display/Space changes.

DeskMotion intentionally avoids periodic desktop-image writes and periodic engine restarts because those operations are plausible causes of visible flashes.

## Architecture

DeskMotion is a Swift Package Manager executable using AppKit and AVFoundation.

The app has four main units:

- `WallpaperEngine`: owns per-screen windows and their players.
- `WallpaperWindow`: an `NSWindow` subclass configured for desktop-level display.
- `VideoLoopController`: owns `AVQueuePlayer`, `AVPlayerItem`, and `AVPlayerLooper`.
- `AppDelegate`: owns the menu bar item and wires user actions to the engine.

The executable runs as an accessory app with a menu bar icon. It scans local MP4 files, starts the first video by default, and exposes menu items for video selection, pause/resume, reload screens, and quit.

## Window Strategy

Each display gets one borderless `NSWindow` sized to `NSScreen.frame`.

Window configuration:

- `level` uses `CGWindowLevelForKey(.desktopWindow)` plus one.
- `collectionBehavior` includes `canJoinAllSpaces`, `stationary`, `ignoresCycle`, and `fullScreenAuxiliary`.
- `ignoresMouseEvents` is true so desktop interaction continues to work.
- `hasShadow` is false.
- Background is black to avoid transparent compositing cost.

The engine keeps windows alive and only updates frames when screens or Spaces change. Switching videos replaces the player item in existing windows rather than destroying and recreating every window.

## Video Strategy

Playback uses `AVQueuePlayer` and `AVPlayerLooper` for seamless local looping. The player is muted and uses `actionAtItemEnd = .none`.

For low overhead:

- Use local file URLs only.
- Use one player per screen so each layer can own sizing independently.
- Use `AVLayerVideoGravity.resizeAspectFill`.
- Pause when explicitly requested.
- Avoid timers in the engine except system notification handling.

## Private API Decision

No private API is required for the initial learning version. The public `CGWindowLevelForKey(.desktopWindow)` route is enough to validate the desktop window technique. Private APIs can be investigated later as a separate experiment if the public window level cannot consistently sit behind desktop icons on the target macOS version.

## Error Handling

- If the cache directory is missing or empty, the app starts with a menu item explaining that no MP4 files were found.
- If a selected video cannot be loaded, the engine logs to stderr and leaves the current wallpaper running.
- If display enumeration returns no screens, the engine stops all windows and retries on the next screen-change notification.

## Testing

Automated tests cover file scanning and engine configuration decisions that do not require rendering a real desktop window. Manual verification covers the AppKit desktop-window behavior:

- Build succeeds with SwiftPM.
- Unit tests pass.
- `swift run DeskMotion` opens a menu bar app and starts a cached MP4 as desktop wallpaper.
- The app can pause, resume, switch videos, reload screens, and quit from the menu.

## Out Of Scope

- Lock screen video wallpaper.
- Downloading wallpapers.
- Per-monitor wallpaper persistence.
- Login item registration.
- App signing, notarization, and Sparkle updates.
- Battery-aware or low-power automatic pause.
