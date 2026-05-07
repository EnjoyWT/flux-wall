# FluxWall macOS App Icon Design

## Goal

Add a production-looking macOS app icon for FluxWall based on the existing Home symbol `play.rectangle.on.rectangle.fill`, then wire it into the app bundle so packaged builds show the icon in Finder, Dock, and Launchpad.

## Chosen Direction

Use the Home symbol as the core silhouette, but render it as a polished macOS app icon instead of a flat SF Symbol export.

- Keep the symbol recognizable so it still matches the app's current UI language.
- Place it on a rounded-square icon canvas suitable for macOS.
- Use a cinematic dark base with subtle blue-cyan highlights to fit the video-wallpaper product theme.
- Add restrained depth and glow so the icon reads as intentional product branding, not a default placeholder.

## Asset Plan

- Create one high-resolution master PNG for the icon artwork.
- Derive a standard macOS `.iconset` from that master.
- Convert the iconset into a final `.icns` file for bundle use.
- Store the final icon asset in the repository under a dedicated resource path used by the app packaging flow.

## Integration Plan

- Point the app bundle configuration at the generated `.icns` file.
- Ensure the packaging/build flow copies the icon into `FluxWall.app`.
- Keep the change scoped to icon resources and bundle metadata only.

## Constraints

- No functional behavior changes.
- No redesign of in-app UI symbols.
- Do not overwrite unrelated packaging or signing changes already in progress.

## Verification

- Build the app bundle locally.
- Confirm the generated app bundle contains the icon resource.
- Confirm Finder/Dock metadata resolves to the new app icon path and format.
