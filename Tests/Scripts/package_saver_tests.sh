#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fake_binary="$tmp_dir/DeskMotionSaver"
printf '#!/usr/bin/env bash\nexit 0\n' > "$fake_binary"
chmod +x "$fake_binary"

OUTPUT_DIR="$tmp_dir/dist" \
DESKMOTION_SAVER_BINARY="$fake_binary" \
SKIP_BUILD=1 \
bash "$repo_root/Scripts/package_saver.sh"

saver="$tmp_dir/dist/DeskMotionSaver.saver"
plist="$saver/Contents/Info.plist"
executable="$saver/Contents/MacOS/DeskMotionSaver"

test -d "$saver"
test -x "$executable"
test -f "$plist"

principal="$(/usr/libexec/PlistBuddy -c 'Print :NSPrincipalClass' "$plist")"
package_type="$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$plist")"
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"

test "$principal" = "DeskMotionSaverView"
test "$package_type" = "BNDL"
test "$bundle_id" = "local.deskmotion.saver"
