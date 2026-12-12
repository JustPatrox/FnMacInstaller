#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDrawableAspect.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -I "$ROOT/Sources" -D "FRAME_SOURCE=\"$ROOT/Sources/FrameCompat.m\"" -framework AppKit -framework QuartzCore -framework Metal "$ROOT/Tests/DrawableAspectProbe.m" "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Sources/PointerCompat.m" -o "$WORK/probe"
FNMAC_WINDOW_REFRESH_POLICY=current "$WORK/probe"
