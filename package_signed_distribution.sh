#!/usr/bin/env bash
# Build, sign, and verify FluxWall.app and FluxWallSaver.saver,
# then package them into one signed but non-notarized PKG.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
output_dir="${OUTPUT_DIR:-$repo_root/dist}"
application_certificate_name="${APPLICATION_CERTIFICATE_NAME:-${CERTIFICATE_NAME:-Developer ID Application: Shanghai Shuheng Information Technology Co., Ltd. (9FG6VCWHU8)}}"
installer_certificate_name="${INSTALLER_CERTIFICATE_NAME:-Developer ID Installer: Shanghai Shuheng Information Technology Co., Ltd. (9FG6VCWHU8)}"
package_app_script="${PACKAGE_APP_SCRIPT:-$repo_root/Scripts/package_app.sh}"
package_saver_script="${PACKAGE_SAVER_SCRIPT:-$repo_root/Scripts/package_saver.sh}"
saver_postinstall_template="${SAVER_POSTINSTALL_TEMPLATE:-$repo_root/Scripts/install_saver_pkg_postinstall.sh}"
package_version="${PACKAGE_VERSION:-1}"

app_bundle="$output_dir/FluxWall.app"
saver_bundle="$output_dir/FluxWallSaver.saver"
pkg_path="$output_dir/FluxWall.pkg"
tmp_dir="$(mktemp -d)"
app_component_pkg="$tmp_dir/FluxWallAppComponent.pkg"
saver_component_pkg="$tmp_dir/FluxWallSaverComponent.pkg"
saver_scripts_dir="$tmp_dir/FluxWallSaverScripts"
trap 'rm -rf "$tmp_dir"' EXIT

require_signing_identity() {
    local identity="$1"

    if ! security find-identity -v 2>/dev/null | grep -F -- "\"$identity\"" >/dev/null; then
        echo "Signing identity not found: $identity" >&2
        exit 1
    fi
}

sign_bundle() {
    local bundle_path="$1"

    if [[ ! -e "$bundle_path" ]]; then
        echo "Bundle not found: $bundle_path" >&2
        exit 1
    fi

    codesign --force --sign "$application_certificate_name" --timestamp --deep "$bundle_path"
    codesign --verify --deep --strict --verbose=2 "$bundle_path"
}

prepare_saver_installer_scripts() {
    if [[ ! -x "$saver_postinstall_template" ]]; then
        echo "Saver postinstall template not found or not executable: $saver_postinstall_template" >&2
        exit 1
    fi

    mkdir -p "$saver_scripts_dir"
    cp "$saver_postinstall_template" "$saver_scripts_dir/postinstall"
    cp -R "$saver_bundle" "$saver_scripts_dir/FluxWallSaver.saver"
    chmod +x "$saver_scripts_dir/postinstall"
}

mkdir -p "$output_dir"

OUTPUT_DIR="$output_dir" bash "$package_app_script" >/dev/null
OUTPUT_DIR="$output_dir" bash "$package_saver_script" >/dev/null

require_signing_identity "$application_certificate_name"
require_signing_identity "$installer_certificate_name"

sign_bundle "$app_bundle"
sign_bundle "$saver_bundle"
prepare_saver_installer_scripts

rm -f "$pkg_path" "$app_component_pkg" "$saver_component_pkg"

pkgbuild \
    --component "$app_bundle" \
    --install-location /Applications \
    --identifier local.fluxwall.app.pkg \
    --version "$package_version" \
    --sign "$installer_certificate_name" \
    --timestamp \
    "$app_component_pkg" >/dev/null

pkgbuild \
    --nopayload \
    --scripts "$saver_scripts_dir" \
    --install-location / \
    --identifier local.fluxwall.saver.pkg \
    --version "$package_version" \
    --sign "$installer_certificate_name" \
    --timestamp \
    "$saver_component_pkg" >/dev/null

productbuild \
    --package "$app_component_pkg" \
    --package "$saver_component_pkg" \
    --identifier local.fluxwall.installer \
    --version "$package_version" \
    --sign "$installer_certificate_name" \
    --timestamp \
    "$pkg_path" >/dev/null

printf '%s\n' "$app_bundle"
printf '%s\n' "$saver_bundle"
printf '%s\n' "$pkg_path"
