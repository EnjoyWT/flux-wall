#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

OUTPUT_DIR="$tmp_dir/dist" bash "$repo_root/Scripts/package_saver.sh" >/dev/null

saver="$tmp_dir/dist/DeskMotionSaver.saver"
loader="$tmp_dir/load_saver.swift"

cat > "$loader" <<'SWIFT'
import AppKit
import Darwin
import ScreenSaver

func fail(_ message: String) -> Never {
    fputs(message + "\n", stderr)
    exit(1)
}

let path = CommandLine.arguments[1]
guard let bundle = Bundle(path: path) else {
    fail("Bundle not found: \(path)")
}

guard bundle.load() else {
    fail("Bundle failed to load: \(path)")
}

guard let saverClass = bundle.principalClass as? ScreenSaverView.Type else {
    fail("Principal class is not a ScreenSaverView: \(String(describing: bundle.principalClass))")
}

guard let view = saverClass.init(frame: NSRect(x: 0, y: 0, width: 320, height: 180), isPreview: true) else {
    fail("ScreenSaverView failed to initialize")
}

view.startAnimation()
view.stopAnimation()
view.startAnimation()
view.stopAnimation()

print(String(describing: type(of: view)))
SWIFT

output="$(swift "$loader" "$saver")"
test "$output" = "DeskMotionSaverView"
