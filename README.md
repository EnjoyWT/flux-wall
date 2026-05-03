# DeskMotion

DeskMotion is a small macOS desktop video wallpaper app built for learning and local experimentation. It uses AppKit desktop-level windows and AVFoundation playback, using local MP4 files from the Wallspace cache for validation.

## Current Scope

- Desktop video wallpaper only.
- No lock-screen integration.
- No network API, account system, updater, or StoreKit.
- No private API in the default implementation.

The default video folder is:

```text
~/Library/Caches/Wallspace/videos/previewhd
```

For focused loop testing, point the app at a custom directory:

```bash
DESKMOTION_VIDEO_DIR=/path/to/mp4-folder swift run DeskMotion
```

For the packaged app:

```bash
DESKMOTION_VIDEO_DIR=/path/to/mp4-folder /Users/sh/Desktop/well/dist/DeskMotion.app/Contents/MacOS/DeskMotion
```

## Run From Source

```bash
cd /Users/sh/Desktop/well
swift run DeskMotion
```

DeskMotion starts as a menu bar app. The menu lets you switch cached videos, pause/resume playback, reload screens, rescan videos, reveal the Wallspace cache, and quit.

## Build A macOS App Bundle

```bash
cd /Users/sh/Desktop/well
Scripts/package_app.sh
Scripts/package_saver.sh
open dist/DeskMotion.app
```

The generated bundles are:

```text
dist/DeskMotion.app
dist/DeskMotionSaver.saver
```

The bundle is unsigned and intended for local learning. If macOS blocks opening it from Finder, run it with:

```bash
open /Users/sh/Desktop/well/dist/DeskMotion.app
```

## Verification

```bash
swift test
swift build -c release
bash Tests/Scripts/package_app_tests.sh
bash Tests/Scripts/package_saver_tests.sh
bash Tests/Scripts/saver_bundle_load_tests.sh
bash Tests/Scripts/install_saver_tests.sh
Scripts/package_app.sh
Scripts/package_saver.sh
```

For a short resource sample:

```bash
open dist/DeskMotion.app
pgrep -fl DeskMotion
ps -p <pid> -o pid,%cpu,rss,command
```

## Architecture

- `WallpaperEngine` keeps one long-lived desktop window per screen.
- `WallpaperWindow` configures the window level, cross-Space behavior, local content geometry, and mouse passthrough.
- `VideoLoopController` uses one `AVPlayer` and an `AVPlayerLayer`.
- Looping seeks back to the start shortly before the media reaches its end, avoiding queue item rollover and the brief black frame that can appear when `AVPlayerLayer` enters the end state.
- `DeskMotionAppDelegate` owns the status item and menu actions.
- `VideoLibrary` scans local MP4 files.

The design intentionally avoids periodic desktop-image writes, AppleScript wallpaper resets, and timer-based engine restarts. Those operations are plausible causes of visible flashes in similar apps.

## Lock Screen / Screen Saver

AppKit desktop windows cannot render on the macOS lock screen. DeskMotion includes a separate ScreenSaver bundle for that path:

```bash
cd /Users/sh/Desktop/well
Scripts/package_saver.sh
Scripts/install_saver.sh
```

This installs:

```text
~/Library/Screen Savers/DeskMotionSaver.saver
```

and sets the current Host's `com.apple.screensaver` module to `DeskMotionSaver`.

On macOS 15, this covers the screen saver / locked screen-saver path. The immediate password prompt background may still be controlled by Apple's `com.apple.wallpaper` store and can remain static until the screen saver starts. A deeper lock-screen wallpaper integration would require working with Apple's private wallpaper store / extension configuration rather than AppKit windows.

## Private API Notes

The first complete version uses public APIs only:

- `NSWindow`
- `CGWindowLevelForKey(.desktopWindow)`
- `AVFoundation`
- `NSWorkspace` notifications

Private APIs can be explored later as a separate experiment if a target macOS version requires placing the video layer below desktop icons more precisely. Keeping the base implementation public makes it easier to debug, build, and reason about resource use.
