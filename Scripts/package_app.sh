#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output_dir="${OUTPUT_DIR:-$repo_root/dist}"
app_name="FluxWall"
app_dir="$output_dir/$app_name.app"
contents_dir="$app_dir/Contents"
macos_dir="$contents_dir/MacOS"
resources_dir="$contents_dir/Resources"
binary_path="${FLUXWALL_BINARY:-$repo_root/.build/release/$app_name}"
icon_build_script="$repo_root/Scripts/build_app_icon.sh"
icon_source="$repo_root/Resources/AppIcon/FluxWall.icns"

bash "$icon_build_script"

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
    swift build -c release --package-path "$repo_root"
fi

if [[ ! -x "$binary_path" ]]; then
    echo "FluxWall executable not found or not executable: $binary_path" >&2
    exit 1
fi

rm -rf "$app_dir"
mkdir -p "$macos_dir" "$resources_dir"

cp "$binary_path" "$macos_dir/$app_name"
cp "$icon_source" "$resources_dir/FluxWall.icns"
chmod +x "$macos_dir/$app_name"

cat > "$contents_dir/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>FluxWall</string>
    <key>CFBundleExecutable</key>
    <string>FluxWall</string>
    <key>CFBundleIconFile</key>
    <string>FluxWall</string>
    <key>CFBundleIdentifier</key>
    <string>local.fluxwall.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>FluxWall</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

printf '%s\n' "$app_dir"
