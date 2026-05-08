# FluxWall Guardrails Skill

Use this skill whenever you modify, add, or remove files in the `flux-wall` project. It ensures technical consistency with the original Wallspace-inspired architecture and enforces the mandatory project regeneration workflow.

## Guidelines

### 1. Project Structure & Build (CRITICAL)
- **Manifest-First**: The project uses `project.yml` for configuration.
- **Regeneration**: After adding, removing, renaming, or relocating ANY source/resource files, you MUST run:
  ```bash
  xcodegen generate
  ```
- **Verification**: Always verify the build after regeneration to catch "Cannot find in scope" errors:
  ```bash
  xcodebuild -project FluxWall.xcodeproj -scheme FluxWall -configuration Debug -sdk macosx build CODE_SIGNING_ALLOWED=NO
  ```

### 2. Architecture & Stability
- **Desktop Engine**: Use long-lived windows reused across screen reloads. Avoid timers for engine restarts.
- **Playback**: Use `AVFoundation` with local files (no network streams for desktop).
- **Looping**: Use boundary observers and seek-to-zero before the end to avoid black frames. Do not rely on `AVQueuePlayer` item rollover.
- **UI**: Status-bar agent (`LSUIElement=true`). Control center is native SwiftUI.

### 3. Media & Cache
- **Storage**: Cached videos live under `~/Library/Caches/FluxWall/videos`.
- **Previews**: The browser should prefer `previewhd`, then `preview`, then root video files.

## Workflow Integration
Whenever a task involves file changes:
1. Implement the changes.
2. Run `xcodegen generate`.
3. Run the `xcodebuild` verification command.
4. If the build fails with "Cannot find in scope", check if the new files are correctly listed or globbed in `project.yml`.
