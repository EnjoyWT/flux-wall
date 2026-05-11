#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

OUTPUT_DIR="$tmp_dir/dist" bash "$repo_root/Scripts/package_saver.sh" >/dev/null

saver="$tmp_dir/dist/FluxWallSaver.saver"
loader="$tmp_dir/load_selected_saver_video.m"
selected_dir="$tmp_dir/current"
fallback_dir="$tmp_dir/fallback"
selected_video="$selected_dir/current.mp4"
fallback_video="$fallback_dir/old.mp4"

mkdir -p "$selected_dir" "$fallback_dir" "$tmp_dir/home"
printf 'current' > "$selected_video"
printf 'old' > "$fallback_video"

cat > "$loader" <<'OBJC'
#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <ScreenSaver/ScreenSaver.h>

static void fail(NSString *message) {
    fprintf(stderr, "%s\n", message.UTF8String);
    exit(1);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 3) {
            fail(@"usage: load_selected_saver_video <saver> <selected-video>");
        }

        NSString *saverPath = [NSString stringWithUTF8String:argv[1]];
        NSString *selectedPath = [NSString stringWithUTF8String:argv[2]];
        NSURL *selectedURL = [NSURL fileURLWithPath:selectedPath];

        NSUserDefaults *appDefaults = [[NSUserDefaults alloc] initWithSuiteName:@"local.fluxwall.app"];
        [appDefaults setObject:selectedURL.absoluteString forKey:@"local.fluxwall.selectedVideoURL"];
        [appDefaults synchronize];

        NSBundle *bundle = [NSBundle bundleWithPath:saverPath];
        if (!bundle || ![bundle load]) {
            fail([NSString stringWithFormat:@"failed to load bundle at %@", saverPath]);
        }

        Class principalClass = bundle.principalClass;
        if (![principalClass isSubclassOfClass:ScreenSaverView.class]) {
            fail(@"principal class is not a ScreenSaverView");
        }

        ScreenSaverView *view = [[principalClass alloc] initWithFrame:NSMakeRect(0, 0, 320, 180) isPreview:YES];
        if (!view) {
            fail(@"failed to initialize saver view");
        }

        NSURL *resolvedURL = [view valueForKey:@"currentVideoURL"];

        if (![resolvedURL.path isEqualToString:selectedURL.path]) {
            fail([NSString stringWithFormat:@"expected %@, got %@", selectedURL.path, resolvedURL.path]);
        }
    }

    return 0;
}
OBJC

clang \
    -fobjc-arc \
    -fmodules \
    -mmacosx-version-min=14.0 \
    "$loader" \
    -o "$tmp_dir/load_selected_saver_video" \
    -framework AppKit \
    -framework Foundation \
    -framework ScreenSaver

HOME="$tmp_dir/home" \
FLUXWALL_VIDEO_DIR="$fallback_dir" \
"$tmp_dir/load_selected_saver_video" "$saver" "$selected_video"
