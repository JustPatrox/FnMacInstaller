#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacFocusTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -O0 -fobjc-arc -framework AppKit -framework QuartzCore "$ROOT/Tests/FullscreenFocusProbe.m" "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Sources/PointerCompat.m" -o "$WORK/probe"
"$WORK/probe"
