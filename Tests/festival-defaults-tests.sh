#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacFestivalTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -I "$ROOT/Sources" -framework Foundation -lz "$ROOT/Tests/FestivalDefaultsTests.m" -o "$WORK/probe"
"$WORK/probe" "$WORK/home"
"$WORK/probe" "$WORK/http" --emit-http
printf '#import <Foundation/Foundation.h>\nBOOL FnMacIsCompatibilityProcess(void){return YES;}\n' > "$WORK/scope.m"
xcrun clang -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -I "$ROOT/Sources" -framework Foundation -lz "$ROOT/Sources/FestivalDefaults.m" "$WORK/scope.m" -o "$WORK/defaults.dylib"
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -framework Foundation -lz "$ROOT/Tests/FestivalHTTPProbe.m" -o "$WORK/http-probe"
codesign --force --sign - "$WORK/defaults.dylib"
DYLD_INSERT_LIBRARIES="$WORK/defaults.dylib" "$WORK/http-probe" "$WORK/http/Documents/FortniteGame/Saved/Cloud/fixture/ClientSettingsIOS.Sav"
