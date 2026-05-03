#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/dist/DeskMotionSaver.saver/Contents/MacOS"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp_dir/dist/DeskMotionSaver.saver/Contents/MacOS/DeskMotionSaver"
chmod +x "$tmp_dir/dist/DeskMotionSaver.saver/Contents/MacOS/DeskMotionSaver"

HOME="$tmp_dir/home" \
SAVER_SOURCE="$tmp_dir/dist/DeskMotionSaver.saver" \
SKIP_DEFAULTS=1 \
bash "$repo_root/Scripts/install_saver.sh"

installed="$tmp_dir/home/Library/Screen Savers/DeskMotionSaver.saver/Contents/MacOS/DeskMotionSaver"
test -x "$installed"
