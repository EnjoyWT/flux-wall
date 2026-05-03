#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fake_binary="$tmp_dir/DeskMotion"
printf '#!/usr/bin/env bash\nexit 0\n' > "$fake_binary"
chmod +x "$fake_binary"

OUTPUT_DIR="$tmp_dir/dist" \
DESKMOTION_BINARY="$fake_binary" \
SKIP_BUILD=1 \
bash "$repo_root/Scripts/package_app.sh"

app="$tmp_dir/dist/DeskMotion.app"
plist="$app/Contents/Info.plist"
executable="$app/Contents/MacOS/DeskMotion"

test -d "$app"
test -x "$executable"
test -f "$plist"

bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
bundle_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$plist")"
is_agent="$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$plist")"

test "$bundle_id" = "local.deskmotion.app"
test "$bundle_name" = "DeskMotion"
test "$is_agent" = "true"
