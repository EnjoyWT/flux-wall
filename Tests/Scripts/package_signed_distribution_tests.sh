#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

bin_dir="$tmp_dir/bin"
mkdir -p "$bin_dir"

app_script="$tmp_dir/package_app.sh"
cat > "$app_script" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

output_dir="${OUTPUT_DIR:?missing OUTPUT_DIR}"
app_dir="$output_dir/FluxWall.app/Contents/MacOS"
mkdir -p "$app_dir"
printf '#!/usr/bin/env bash\nexit 0\n' > "$app_dir/FluxWall"
chmod +x "$app_dir/FluxWall"
SCRIPT
chmod +x "$app_script"

saver_script="$tmp_dir/package_saver.sh"
cat > "$saver_script" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

output_dir="${OUTPUT_DIR:?missing OUTPUT_DIR}"
saver_dir="$output_dir/FluxWallSaver.saver/Contents/MacOS"
mkdir -p "$saver_dir"
printf '#!/usr/bin/env bash\nexit 0\n' > "$saver_dir/FluxWallSaver"
chmod +x "$saver_dir/FluxWallSaver"
SCRIPT
chmod +x "$saver_script"

codesign_log="$tmp_dir/codesign.log"
cat > "$bin_dir/codesign" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >> "$CODESIGN_LOG"
exit 0
SCRIPT
chmod +x "$bin_dir/codesign"

cat > "$bin_dir/pkgbuild" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >> "$PKGBUILD_LOG"

for ((i = 1; i <= $#; i++)); do
    if [[ "${!i}" == "--scripts" ]]; then
        next_index=$((i + 1))
        scripts_dir="${!next_index}"

        test -x "$scripts_dir/postinstall"
        test -x "$scripts_dir/FluxWallSaver.saver/Contents/MacOS/FluxWallSaver"
        grep -F -- 'Library/Screen Savers' "$scripts_dir/postinstall" >/dev/null
    fi
done

target="${@: -1}"
mkdir -p "$(dirname "$target")"
printf 'pkgbuild placeholder\n' > "$target"
SCRIPT
chmod +x "$bin_dir/pkgbuild"

cat > "$bin_dir/productbuild" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >> "$PRODUCTBUILD_LOG"

target="${@: -1}"
mkdir -p "$(dirname "$target")"
printf 'productbuild placeholder\n' > "$target"
SCRIPT
chmod +x "$bin_dir/productbuild"

cat > "$bin_dir/security" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

if [[ "$1" == "find-identity" ]]; then
    cat <<'EOF'
  1) EXAMPLEAPP "Developer ID Application: Example Corp (TEAMID)"
  2) EXAMPLEINSTALLER "Developer ID Installer: Example Corp (TEAMID)"
     2 valid identities found
EOF
    exit 0
fi

echo "unexpected security invocation: $*" >&2
exit 1
SCRIPT
chmod +x "$bin_dir/security"

pkgbuild_log="$tmp_dir/pkgbuild.log"
productbuild_log="$tmp_dir/productbuild.log"

PATH="$bin_dir:$PATH" \
OUTPUT_DIR="$tmp_dir/dist" \
PACKAGE_APP_SCRIPT="$app_script" \
PACKAGE_SAVER_SCRIPT="$saver_script" \
CERTIFICATE_NAME="Developer ID Application: Example Corp (TEAMID)" \
INSTALLER_CERTIFICATE_NAME="Developer ID Installer: Example Corp (TEAMID)" \
CODESIGN_LOG="$codesign_log" \
PKGBUILD_LOG="$pkgbuild_log" \
PRODUCTBUILD_LOG="$productbuild_log" \
bash "$repo_root/package_signed_distribution.sh"

test -d "$tmp_dir/dist/FluxWall.app"
test -d "$tmp_dir/dist/FluxWallSaver.saver"
test -f "$tmp_dir/dist/FluxWall.pkg"

grep -F -- '--force --sign Developer ID Application: Example Corp (TEAMID) --timestamp' "$codesign_log" >/dev/null
grep -F -- '--verify --deep --strict --verbose=2' "$codesign_log" >/dev/null
grep -F -- "$tmp_dir/dist/FluxWall.app" "$codesign_log" >/dev/null
grep -F -- "$tmp_dir/dist/FluxWallSaver.saver" "$codesign_log" >/dev/null
grep -F -- "--component $tmp_dir/dist/FluxWall.app" "$pkgbuild_log" >/dev/null
grep -F -- '--install-location /Applications' "$pkgbuild_log" >/dev/null
grep -F -- '--nopayload' "$pkgbuild_log" >/dev/null
grep -F -- '--scripts' "$pkgbuild_log" >/dev/null
grep -F -- '--sign Developer ID Installer: Example Corp (TEAMID) --timestamp' "$pkgbuild_log" >/dev/null
grep -F -- "$tmp_dir/dist/FluxWall.pkg" "$productbuild_log" >/dev/null
grep -F -- '--sign Developer ID Installer: Example Corp (TEAMID) --timestamp' "$productbuild_log" >/dev/null
