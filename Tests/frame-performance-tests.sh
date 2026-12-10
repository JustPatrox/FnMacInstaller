#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacFramePerformance.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -D FRAME_PERFORMANCE_FIX -I "$ROOT/Sources" -framework AppKit -framework QuartzCore "$ROOT/Tests/FramePerformanceProbe.m" "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Sources/PointerCompat.m" -o "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=current "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=1.6.1 "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=1.6.2 "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=1.6.3 "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=1.6.4 "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=unknown "$WORK/probe"

xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -framework AppKit -framework QuartzCore "$ROOT/Tests/IdleWindowProbe.m" "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Sources/PointerCompat.m" -o "$WORK/idle-window"
for policy in current 1.6.1 1.6.2 1.6.3 1.6.4; do
    FNMAC_WINDOW_REFRESH_POLICY=$policy "$WORK/idle-window"
done
