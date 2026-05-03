#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/dist/FluxWallSaver.saver/Contents/MacOS"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp_dir/dist/FluxWallSaver.saver/Contents/MacOS/FluxWallSaver"
chmod +x "$tmp_dir/dist/FluxWallSaver.saver/Contents/MacOS/FluxWallSaver"

HOME="$tmp_dir/home" \
SAVER_SOURCE="$tmp_dir/dist/FluxWallSaver.saver" \
SKIP_DEFAULTS=1 \
bash "$repo_root/Scripts/install_saver.sh"

installed="$tmp_dir/home/Library/Screen Savers/FluxWallSaver.saver/Contents/MacOS/FluxWallSaver"
test -x "$installed"
