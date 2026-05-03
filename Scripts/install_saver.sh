#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
saver_source="${SAVER_SOURCE:-$repo_root/dist/DeskMotionSaver.saver}"
saver_dest_dir="$HOME/Library/Screen Savers"
saver_dest="$saver_dest_dir/DeskMotionSaver.saver"

if [[ ! -d "$saver_source" ]]; then
    "$repo_root/Scripts/package_saver.sh" >/dev/null
fi

if [[ ! -d "$saver_source" ]]; then
    echo "DeskMotionSaver.saver not found: $saver_source" >&2
    exit 1
fi

mkdir -p "$saver_dest_dir"
rm -rf "$saver_dest"
cp -R "$saver_source" "$saver_dest"

if [[ "${SKIP_DEFAULTS:-0}" != "1" ]]; then
    defaults -currentHost write com.apple.screensaver moduleDict -dict \
        moduleName "DeskMotionSaver" \
        path "$saver_dest" \
        type 0
    killall cfprefsd 2>/dev/null || true
fi

printf '%s\n' "$saver_dest"
