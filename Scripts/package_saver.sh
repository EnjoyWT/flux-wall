#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output_dir="${OUTPUT_DIR:-$repo_root/dist}"
saver_name="DeskMotionSaver"
saver_dir="$output_dir/$saver_name.saver"
contents_dir="$saver_dir/Contents"
macos_dir="$contents_dir/MacOS"
resources_dir="$contents_dir/Resources"
binary_path="${DESKMOTION_SAVER_BINARY:-$repo_root/.build/saver/$saver_name}"

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
    mkdir -p "$(dirname "$binary_path")"
    clang \
        -fobjc-arc \
        -fmodules \
        -mmacosx-version-min=15.0 \
        -bundle \
        "$repo_root/Sources/DeskMotionSaver/DeskMotionSaverView.m" \
        -o "$binary_path" \
        -framework ScreenSaver \
        -framework AVFoundation \
        -framework QuartzCore \
        -framework AppKit
fi

if [[ ! -x "$binary_path" ]]; then
    echo "DeskMotionSaver executable not found or not executable: $binary_path" >&2
    exit 1
fi

rm -rf "$saver_dir"
mkdir -p "$macos_dir" "$resources_dir"

cp "$binary_path" "$macos_dir/$saver_name"
chmod +x "$macos_dir/$saver_name"

cat > "$contents_dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>DeskMotionSaver</string>
    <key>CFBundleIdentifier</key>
    <string>local.deskmotion.saver</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>DeskMotionSaver</string>
    <key>CFBundlePackageType</key>
    <string>BNDL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSPrincipalClass</key>
    <string>DeskMotionSaverView</string>
</dict>
</plist>
PLIST

printf '%s\n' "$saver_dir"
