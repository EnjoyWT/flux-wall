# FluxWall Signed PKG Distribution Design

## Goal

Change the signed distribution flow so FluxWall ships as one signed but non-notarized `pkg`.

## Chosen Direction

Keep the existing app and saver bundle builders as the source of truth for producing `FluxWall.app` and `FluxWallSaver.saver`. Update the root distribution script so it signs and verifies both bundles, then creates a signed installer package that installs the app into `/Applications` and the saver into the logged-in user's `~/Library/Screen Savers`.

- Preserve Developer ID Application signing with trusted timestamps on both bundles.
- Sign installer artifacts with Developer ID Installer.
- Do not add notarization or stapling.

## Packaging Plan

- Keep `Scripts/package_app.sh` responsible for producing `dist/FluxWall.app`.
- Keep `Scripts/package_saver.sh` responsible for producing `dist/FluxWallSaver.saver`.
- Add a dedicated installer postinstall script for the saver bundle.
- Update `package_signed_distribution.sh` to:
  - build both bundles into `dist/`
  - sign and verify both bundles
  - create an app component package for `/Applications`
  - create a saver scripts package that installs into the logged-in user's home directory
  - synthesize a final signed `dist/FluxWall.pkg`

## Documentation Plan

- Update the README signed-distribution section so it states that the output is one `pkg`.
- State explicitly that the installer places the app in `/Applications` and the saver in `~/Library/Screen Savers`.
- State explicitly that the flow signs the bundles and installer, but does not notarize them.
- Add the same expectation to the root packaging script header comment.

## Test Plan

- Update the shell test for the root distribution script.
- Replace the `hdiutil` stub with `pkgbuild`, `productbuild`, and `security` stubs.
- Assert that the script still signs and verifies both bundles.
- Assert that the saver installer scripts include both the postinstall script and the saver payload.
- Assert that `dist/FluxWall.pkg` is produced.

## Constraints

- Do not change the internal build logic of the app or saver packaging scripts beyond what is required for the installer packaging flow.
- Do not silently fall back to an unsigned installer.
- Keep the saver installation target scoped to the logged-in user instead of `/Library/Screen Savers`.

## Verification

- Run the updated shell packaging test.
- Run the signed distribution script locally to confirm whether the required signing identities are present.
- If the local machine has both Developer ID Application and Developer ID Installer identities, verify that `dist/FluxWall.pkg` is produced.
