#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacPointerTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -O2 -fobjc-arc -framework Foundation -framework AppKit "$ROOT/Sources/PointerCompat.m" "$ROOT/Tests/PointerProbe.m" -o "$WORK/PointerProbe"
xcrun clang -dynamiclib "$ROOT/Tests/PointerProvider.c" -o "$WORK/PointerProvider.dylib"
xcrun clang -dynamiclib -DFNMAC_READ_ONLY_PROVIDER=1 "$ROOT/Tests/PointerProvider.c" -o "$WORK/ReadOnlyProvider.dylib"
"$WORK/PointerProbe" "$WORK/PointerProvider.dylib" "$WORK/ReadOnlyProvider.dylib"
