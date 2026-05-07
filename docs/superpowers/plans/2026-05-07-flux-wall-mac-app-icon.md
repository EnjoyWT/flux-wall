# FluxWall macOS App Icon Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a polished macOS app icon based on the Home symbol and ensure both Xcode builds and `Scripts/package_app.sh` bundles include the icon.

**Architecture:** Generate a deterministic icon master image from a small Swift/AppKit renderer, derive a standard `.iconset` plus `.icns` bundle asset, then wire that asset into the bundle metadata used by both the Xcode target and the shell packaging flow. Guard the packaging path with a shell test that asserts the icon file and `CFBundleIconFile` entry exist.

**Tech Stack:** Swift Package Manager, AppKit image rendering, shell packaging scripts, `iconutil`, existing bash test scripts

---

### Task 1: Lock the bundle requirement with a failing packaging test

**Files:**
- Modify: `Tests/Scripts/package_app_tests.sh`

- [ ] **Step 1: Extend the packaging assertions to require the icon resource and icon plist key**

```bash
icon_file="$app/Contents/Resources/FluxWall.icns"
icon_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$plist")"

test -f "$icon_file"
test "$icon_name" = "FluxWall"
```

- [ ] **Step 2: Run the packaging test to verify it fails before implementation**

Run: `bash Tests/Scripts/package_app_tests.sh`
Expected: FAIL because `Contents/Resources/FluxWall.icns` does not exist and `CFBundleIconFile` is missing

### Task 2: Add deterministic icon generation assets

**Files:**
- Create: `Scripts/render_app_icon.swift`
- Create: `Scripts/build_app_icon.sh`
- Create: `Resources/AppIcon/FluxWall.iconset/.gitkeep`

- [ ] **Step 1: Add a Swift renderer that draws the Home-symbol-inspired artwork to a 1024x1024 PNG**

```swift
// Render a rounded-square cinematic background and a centered
// play-rectangle symbol approximation into a master PNG.
```

- [ ] **Step 2: Add a build script that renders the master PNG, resizes it into the required iconset filenames, and runs `iconutil`**

Run: `bash Scripts/build_app_icon.sh`
Expected: creates `Resources/AppIcon/FluxWall.iconset/*` and `Resources/AppIcon/FluxWall.icns`

### Task 3: Wire the icon into packaging and Xcode metadata

**Files:**
- Modify: `Scripts/package_app.sh`
- Modify: `Xcode/FluxWall-Info.plist`
- Modify: `project.yml`

- [ ] **Step 1: Copy the generated `.icns` into `Contents/Resources` during shell packaging and set `CFBundleIconFile`**

```bash
icon_source="$repo_root/Resources/AppIcon/FluxWall.icns"
cp "$icon_source" "$resources_dir/FluxWall.icns"
```

- [ ] **Step 2: Point the app target metadata at the same icon name for Xcode builds**

```yaml
settings:
  base:
    ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
```

```xml
<key>CFBundleIconFile</key>
<string>FluxWall</string>
```

### Task 4: Verify the generated bundle and tests

**Files:**
- No additional files

- [ ] **Step 1: Rebuild the icon assets**

Run: `bash Scripts/build_app_icon.sh`
Expected: `FluxWall.icns` regenerated without errors

- [ ] **Step 2: Re-run the packaging test**

Run: `bash Tests/Scripts/package_app_tests.sh`
Expected: PASS

- [ ] **Step 3: Build a release app bundle and inspect the icon wiring**

Run: `bash Scripts/package_app.sh`
Expected: prints `dist/FluxWall.app`

Run: `/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' dist/FluxWall.app/Contents/Info.plist`
Expected: `FluxWall`

Run: `test -f dist/FluxWall.app/Contents/Resources/FluxWall.icns`
Expected: exit 0
