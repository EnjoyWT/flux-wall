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

cat > "$bin_dir/ditto" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail

target="${@: -1}"
mkdir -p "$(dirname "$target")"
printf 'zip placeholder\n' > "$target"
SCRIPT
chmod +x "$bin_dir/ditto"

PATH="$bin_dir:$PATH" \
OUTPUT_DIR="$tmp_dir/dist" \
PACKAGE_APP_SCRIPT="$app_script" \
PACKAGE_SAVER_SCRIPT="$saver_script" \
CERTIFICATE_NAME="Developer ID Application: Example Corp (TEAMID)" \
CODESIGN_LOG="$codesign_log" \
bash "$repo_root/package_signed_distribution.sh"

test -d "$tmp_dir/dist/FluxWall.app"
test -d "$tmp_dir/dist/FluxWallSaver.saver"
test -f "$tmp_dir/dist/FluxWall-signed.zip"
test -f "$tmp_dir/dist/FluxWallSaver-signed.zip"

grep -F -- '--force --sign Developer ID Application: Example Corp (TEAMID) --timestamp' "$codesign_log" >/dev/null
grep -F -- '--verify --deep --strict --verbose=2' "$codesign_log" >/dev/null
grep -F -- "$tmp_dir/dist/FluxWall.app" "$codesign_log" >/dev/null
grep -F -- "$tmp_dir/dist/FluxWallSaver.saver" "$codesign_log" >/dev/null
