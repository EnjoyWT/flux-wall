#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
console_user="$(stat -f '%Su' /dev/console)"

if [[ -z "$console_user" || "$console_user" == "root" ]]; then
    echo "Unable to determine the logged-in user for FluxWallSaver installation." >&2
    exit 1
fi

console_group="$(id -gn "$console_user")"
user_home="$(dscl . -read "/Users/$console_user" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"

if [[ -z "$user_home" || ! -d "$user_home" ]]; then
    echo "Unable to determine home directory for user: $console_user" >&2
    exit 1
fi

saver_source="$script_dir/FluxWallSaver.saver"
saver_dest_dir="$user_home/Library/Screen Savers"
saver_dest="$saver_dest_dir/FluxWallSaver.saver"

if [[ ! -d "$saver_source" ]]; then
    echo "FluxWallSaver payload not found next to installer postinstall script." >&2
    exit 1
fi

install -d -o "$console_user" -g "$console_group" "$saver_dest_dir"
rm -rf "$saver_dest"
ditto "$saver_source" "$saver_dest"
chown -R "$console_user:$console_group" "$saver_dest"
