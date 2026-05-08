---
name: flux-wall-signed-pkg-packaging
description: Use when building or refreshing FluxWall release artifacts, when the user asks to sign/package the macOS app, or when a task involves producing the non-notarized distribution PKG that installs FluxWall.app and FluxWallSaver.saver into their final destinations.
---

# FluxWall Signed PKG Packaging

## Overview

Use this skill for FluxWall release packaging work. The project ships one signed but non-notarized `pkg`.

The source of truth is the root script:

```bash
bash package_signed_distribution.sh
```

Do not replace this flow with ad hoc `codesign`, `pkgbuild`, `productbuild`, or manual Installer packaging steps unless the user explicitly asks for a different packaging path.

## When to Use

- The user asks to package, archive, sign, or export FluxWall for distribution.
- The task mentions `pkg`, `Developer ID`, `codesign`, `pkgbuild`, `productbuild`, or release artifacts.
- The task needs the current distribution outputs under `dist/`.
- The user wants to confirm what the signed packaging flow does.

Do not use this skill for notarization work. This project intentionally signs the bundles and installer but does not notarize them.

## Artifact Contract

The packaging flow must produce:

```text
dist/FluxWall.app
dist/FluxWallSaver.saver
dist/FluxWall.pkg
```

The installer must place:

```text
/Applications/FluxWall.app
~/Library/Screen Savers/FluxWallSaver.saver
```

## Workflow

### 1. Run the focused packaging test first

Use the targeted shell test before changing or relying on the packaging flow:

```bash
bash Tests/Scripts/package_signed_distribution_tests.sh
```

If this fails, fix the packaging script or the test before claiming the distribution flow works.

### 2. Check the required signing identities

The machine needs both certificate types:

- `Developer ID Application`
- `Developer ID Installer`

Verify them with:

```bash
security find-identity -v
```

If the installer identity is missing, do not claim that real PKG signing works on this machine.

### 3. Run the packaging script

Execute:

```bash
bash package_signed_distribution.sh
```

This script is responsible for:

- building `FluxWall.app`
- building `FluxWallSaver.saver`
- signing both bundles with the configured `Developer ID Application` certificate
- verifying both signatures
- creating installer component packages with `pkgbuild`
- signing the final installer with `Developer ID Installer`
- packaging both install actions into `dist/FluxWall.pkg`

### 4. Verify the output paths

Confirm these files exist after packaging:

```bash
test -d dist/FluxWall.app
test -d dist/FluxWallSaver.saver
test -f dist/FluxWall.pkg
```

### 5. Report the install targets accurately

When describing the installer behavior, use these destinations exactly:

- `FluxWall.app` installs to `/Applications`
- `FluxWallSaver.saver` installs to the logged-in user's `~/Library/Screen Savers`

Do not describe this package as a drag-and-drop DMG.

## Reporting

When using this skill, report these facts back to the user:

- whether `bash Tests/Scripts/package_signed_distribution_tests.sh` passed
- whether `security find-identity -v` showed both required identities
- whether `bash package_signed_distribution.sh` passed
- whether `dist/FluxWall.app`, `dist/FluxWallSaver.saver`, and `dist/FluxWall.pkg` were produced
- whether any warnings or certificate blockers appeared during packaging

Do not claim the packaging is complete unless those checks were run in the current session.

## Common Mistakes

- Treating the installer as a DMG-style drag-and-drop package.
- Saying the build is notarized. It is signed only.
- Using only a `Developer ID Application` certificate and assuming that is enough for PKG signing.
- Verifying only that `dist/FluxWall.pkg` exists, without confirming the required signing identities were present.
- Running manual `pkgbuild` or `productbuild` commands separately and drifting away from `package_signed_distribution.sh`.
