# FluxWall Signed DMG Distribution Design

## Goal

Change the signed distribution flow so FluxWall ships as one signed but non-notarized `dmg` that contains both `FluxWall.app` and `FluxWallSaver.saver`.

## Chosen Direction

Keep the existing bundle packaging scripts as the source of truth for building the app and screen saver bundles. Update the root distribution script so it signs and verifies both bundles, stages them together in a temporary disk image folder, and emits a single `FluxWall.dmg`.

- Preserve Developer ID signing with trusted timestamps on both bundles.
- Do not add notarization, stapling, or any notarization prerequisites.
- Make the `dmg` the primary signed distribution artifact.

## Packaging Plan

- Keep `Scripts/package_app.sh` responsible for producing `dist/FluxWall.app`.
- Keep `Scripts/package_saver.sh` responsible for producing `dist/FluxWallSaver.saver`.
- Update `package_signed_distribution.sh` to:
  - build both bundles into `dist/`
  - sign and verify both bundles with the configured certificate
  - copy both bundles into a temporary DMG staging directory
  - create `dist/FluxWall.dmg` from that staging directory with `hdiutil`
  - print the final bundle and `dmg` paths

## Documentation Plan

- Update the README signed-distribution section so it states that the output is one `dmg` containing both signed bundles.
- State explicitly that the flow signs the bundles but does not notarize them.
- Add the same expectation to the root packaging script header comment so the behavior is visible where the command is maintained.

## Test Plan

- Update the shell test for the root distribution script.
- Replace the current `ditto` stub with an `hdiutil` stub.
- Assert that the script still signs and verifies both bundles.
- Assert that `dist/FluxWall.dmg` is produced and the old signed `zip` artifacts are no longer expected.

## Constraints

- Do not change the internal build logic of the app or saver packaging scripts beyond what is required for the new aggregate distribution flow.
- Do not introduce notarization, stapling, or Gatekeeper bypass logic.
- Keep the output layout under `dist/` simple and deterministic.

## Verification

- Run the updated shell packaging test.
- Run the signed distribution script locally to confirm `FluxWall.app`, `FluxWallSaver.saver`, and `FluxWall.dmg` are produced.
- Verify the final `dmg` mounts with both bundles present.
