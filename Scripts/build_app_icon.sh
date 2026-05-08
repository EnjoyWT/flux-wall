#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
icon_root="$repo_root/Resources/AppIcon"
master_png="$icon_root/FluxWall-master.png"
app_resource_png="$repo_root/Sources/FluxWallApp/Resources/AppIcon.png"
iconset_dir="$icon_root/FluxWall.iconset"
icns_path="$icon_root/FluxWall.icns"

mkdir -p "$iconset_dir"

swift "$repo_root/Scripts/render_app_icon.swift" "$master_png"
cp "$master_png" "$app_resource_png"

declare -a icon_sizes=(
  "16"
  "32"
  "128"
  "256"
  "512"
)

for size in "${icon_sizes[@]}"; do
  sips -z "$size" "$size" "$master_png" --out "$iconset_dir/icon_${size}x${size}.png" >/dev/null
  double_size=$(( size * 2 ))
  sips -z "$double_size" "$double_size" "$master_png" --out "$iconset_dir/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "$iconset_dir" -o "$icns_path"
