# Flux Wall AppKit Control Center Design

## Goal

Turn the migrated desktop-video-wallpaper prototype into a polished macOS status-bar utility named Flux Wall, with a native AppKit control center, clear status controls, and a settings area that includes Start on Login.

## Scope

- Keep the low-overhead desktop wallpaper engine based on borderless AppKit windows and `AVPlayerLayer`.
- Replace the prototype-only status menu with a more complete AppKit status-bar app and control window.
- Provide a main control window with Dashboard, Library, Lock Screen, and Settings sections.
- Implement Start on Login through `SMAppService.mainApp`.
- Keep immediate lock-screen wallpaper integration honest: it is not solved by ScreenSaverEngine and remains an experimental/private API path.

## Architecture

- `FluxWallCore` owns playback, video discovery, selection policy, login item control, and the main runtime model.
- `FluxWallApp` owns the AppKit app delegate, status-bar menu, control window, and app lifecycle.
- Packaging scripts build `FluxWall.app` and keep the screen saver scripts available as a separate research artifact, but the product UI does not present ScreenSaverEngine as the lock-screen solution.

## UI

The app uses a quiet productivity-tool layout: a sidebar for sections, a compact status header, dense video list, clear primary controls, and a settings page with native controls. It avoids marketing-page treatment and avoids decorative gradients. The status bar menu exposes pause/resume, rescan, reveal cache, Start on Login, open control center, and quit.

## Testing

- Existing engine tests remain in place under `FluxWallTests`.
- New tests cover runtime state transitions, status labels, and login item toggling through a fake service.
- Script tests verify `FluxWall.app` packaging metadata.
