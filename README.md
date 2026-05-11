# FluxWall

FluxWall is a native macOS desktop video wallpaper app built for learning and local experimentation. It uses AppKit desktop-level windows, AVFoundation playback, a SwiftUI control center, and status-bar controls.

## Current Scope

- Desktop video wallpaper only.
- Immediate lock-screen wallpaper integration is not implemented yet.
- Home uses the live Wallspace API, stores mirrored metadata in FluxWall's own cache, and downloads preview videos on demand before applying them as wallpapers.
- No account system, updater, or StoreKit.
- No private API in the default implementation.

The default video folder is:

```text
~/Library/Caches/FluxWall/videos/previewhd
```

For focused loop testing, point the app at a custom directory:

```bash
FLUXWALL_VIDEO_DIR=/path/to/mp4-folder swift run FluxWall
```

For the packaged app:

```bash
FLUXWALL_VIDEO_DIR=/path/to/mp4-folder /Users/sh/Desktop/sidework/flux-wall/dist/FluxWall.app/Contents/MacOS/FluxWall
```

## Run From Source

```bash
cd /Users/sh/Desktop/sidework/flux-wall
swift run FluxWall
```

FluxWall starts as a status-bar app and opens a SwiftUI control center. The status-bar menu exposes playback, reload, rescan, cache reveal, Start on Login, and quit actions.

## Build A macOS App Bundle

```bash
cd /Users/sh/Desktop/sidework/flux-wall
Scripts/package_app.sh
Scripts/package_saver.sh
open dist/FluxWall.app
```

The generated bundles are:

```text
dist/FluxWall.app
dist/FluxWallSaver.saver
```

The bundle is unsigned and intended for local learning. If macOS blocks opening it from Finder, run it with:

```bash
open /Users/sh/Desktop/sidework/flux-wall/dist/FluxWall.app
```

## Build Signed Distribution PKG

Use the root packaging script to build, sign, verify, and package both the app and screen saver bundle into one `pkg` with the configured Developer ID certificates:

```bash
cd /Users/sh/Desktop/sidework/flux-wall
bash package_signed_distribution.sh
```

Generated distribution artifacts:

```text
dist/FluxWall.app
dist/FluxWallSaver.saver
dist/FluxWall.pkg
```

The installer places:

- `FluxWall.app` in `/Applications`
- `FluxWallSaver.saver` in the logged-in user's `~/Library/Screen Savers`

This path signs the app and saver bundles with Developer ID Application, signs the installer packages with Developer ID Installer, and adds trusted timestamps. It does not notarize the app, saver, or installer. On colleague machines, macOS may still require a first-launch manual override in Privacy & Security.

## Verification

```bash
swift test
swift build -c release
bash Tests/Scripts/package_app_tests.sh
bash Tests/Scripts/package_saver_tests.sh
bash Tests/Scripts/saver_selected_video_tests.sh
bash Tests/Scripts/package_signed_distribution_tests.sh
bash Tests/Scripts/saver_bundle_load_tests.sh
bash Tests/Scripts/install_saver_tests.sh
Scripts/package_app.sh
Scripts/package_saver.sh
bash package_signed_distribution.sh
```

For a short resource sample:

```bash
open dist/FluxWall.app
pgrep -fl FluxWall
ps -p <pid> -o pid,%cpu,rss,command
```

## Architecture

- `WallpaperEngine` keeps one long-lived desktop window per screen.
- `WallpaperWindow` configures the window level, cross-Space behavior, local content geometry, and mouse passthrough.
- `VideoLoopController` uses one `AVPlayer` and an `AVPlayerLayer`.
- Looping seeks back to the start shortly before the media reaches its end, avoiding queue item rollover and the brief black frame that can appear when `AVPlayerLayer` enters the end state.
- `FluxWallRuntime` owns app state, video selection, playback commands, and login-item state.
- `FluxWallAppDelegate` owns the AppKit status item, menu actions, and control-center window.
- `FluxWallControlWindowController` hosts the SwiftUI control center.
- `FluxWallControlRootView` provides Home, Library, shared preview detail, and Settings.
- `WallspaceAPIService` requests the live Wallspace home feed from Supabase Functions.
- `WallspaceRemoteCatalogLoader` maps the home feed into the existing UI catalog model.
- `RemoteWallpaperPreparationService` downloads a remote preview video into the local cache before the wallpaper engine applies it.
- `WallspaceCacheCatalogLoader` reads FluxWall-cached home metadata, posters, and preview video locations.
- `FavoriteWallpaperStore` persists saved wallpaper ids for Library.
- `VideoLibrary` scans local MP4 files.

The design intentionally avoids periodic desktop-image writes, AppleScript wallpaper resets, and timer-based engine restarts. Those operations are plausible causes of visible flashes in similar apps.

## Lock Screen

AppKit desktop windows cannot render on the immediate macOS lock screen. `ScreenSaverEngine` is a different path and does not control the password prompt background.

FluxWall keeps the old screen saver bundle as a research artifact:

```bash
cd /Users/sh/Desktop/sidework/flux-wall
Scripts/package_saver.sh
Scripts/install_saver.sh
```

This installs:

```text
~/Library/Screen Savers/FluxWallSaver.saver
```

Immediate lock-screen wallpaper integration requires a separate private `com.apple.wallpaper` / wallpaper extension experiment.

## Private API Notes

The first complete version uses public APIs only:

- `NSWindow`
- `CGWindowLevelForKey(.desktopWindow)`
- `AVFoundation`
- `NSWorkspace` notifications

Private APIs can be explored later as a separate experiment if a target macOS version requires placing the video layer below desktop icons more precisely. Keeping the base implementation public makes it easier to debug, build, and reason about resource use.
