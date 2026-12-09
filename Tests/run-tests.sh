#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/UpdateTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -module-cache-path "$WORK/cache" "$ROOT/Sources/ReleaseUpdater.swift" "$WORK/main.swift" -o "$WORK/UpdateTests"
"$WORK/UpdateTests" "$ROOT"
"$ROOT/Tests/build-tests.sh"
"$ROOT/Tests/install-tests.sh"
"$ROOT/Tests/pointer-tests.sh"
"$ROOT/Tests/discord-tests.sh"
"$ROOT/Tests/rpc-mode-tests.sh"
"$ROOT/Tests/rpc-state-tests.sh"
"$ROOT/Tests/startup-tests.sh"
"$ROOT/Tests/options-tests.sh"
"$ROOT/Tests/frame-performance-tests.sh"
"$ROOT/Tests/frame-pacing-tests.sh"
"$ROOT/Tests/movie-tests.sh"
"$ROOT/Tests/movie-io-performance-tests.sh"
"$ROOT/FnMacInstaller.app/Contents/MacOS/FnMacInstaller" --default-destination
"$ROOT/FnMacInstaller.app/Contents/MacOS/FnMacInstaller" --presentation-check
"$ROOT/Tests/discovery-tests.sh"
"$ROOT/Tests/vault-tests.sh"
"$ROOT/Tests/session-tests.sh"
"$ROOT/Tests/store-tests.sh"
xcrun clang -arch arm64 -O2 -fobjc-arc -framework Foundation -framework AppKit "$ROOT/Sources/FreeResizeProbe.m" -o "$WORK/FreeResizeProbe"
codesign --force --sign - "$WORK/FreeResizeProbe"
DYLD_INSERT_LIBRARIES="$ROOT/FnMacInstaller.app/Contents/Resources/Fortnite.app/Contents/Resources/FnMacFrameCompat.dylib" "$WORK/FreeResizeProbe"
