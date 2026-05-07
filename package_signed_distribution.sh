#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
output_dir="${OUTPUT_DIR:-$repo_root/dist}"
certificate_name="${CERTIFICATE_NAME:-Developer ID Application: Shanghai Shuheng Information Technology Co., Ltd. (9FG6VCWHU8)}"
package_app_script="${PACKAGE_APP_SCRIPT:-$repo_root/Scripts/package_app.sh}"
package_saver_script="${PACKAGE_SAVER_SCRIPT:-$repo_root/Scripts/package_saver.sh}"

app_bundle="$output_dir/FluxWall.app"
saver_bundle="$output_dir/FluxWallSaver.saver"
app_zip="$output_dir/FluxWall-signed.zip"
saver_zip="$output_dir/FluxWallSaver-signed.zip"

sign_bundle() {
    local bundle_path="$1"

    if [[ ! -e "$bundle_path" ]]; then
        echo "Bundle not found: $bundle_path" >&2
        exit 1
    fi

    codesign --force --sign "$certificate_name" --timestamp --deep "$bundle_path"
    codesign --verify --deep --strict --verbose=2 "$bundle_path"
}

mkdir -p "$output_dir"

OUTPUT_DIR="$output_dir" bash "$package_app_script" >/dev/null
OUTPUT_DIR="$output_dir" bash "$package_saver_script" >/dev/null

sign_bundle "$app_bundle"
sign_bundle "$saver_bundle"

rm -f "$app_zip" "$saver_zip"
ditto -c -k --keepParent "$app_bundle" "$app_zip"
ditto -c -k --keepParent "$saver_bundle" "$saver_zip"

printf '%s\n' "$app_bundle"
printf '%s\n' "$saver_bundle"
printf '%s\n' "$app_zip"
printf '%s\n' "$saver_zip"
