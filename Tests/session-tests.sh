#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacSessionTests.XXXXXX")"
trap 'if [ -n "${LIB:-}" ] && [ -n "${ID:-}" ]; then DYLD_INSERT_LIBRARIES="$LIB" "$PROBE" delete "$ID" >/dev/null 2>&1 || true; fi; rm -rf "$WORK"' EXIT HUP INT TERM
SDK="$(xcrun --show-sdk-path)"
APP="$WORK/SessionProbe.app";mkdir -p "$APP/Contents/MacOS"
python3 - "$APP" "$WORK" <<'PY'
import plistlib,sys
from pathlib import Path
p,w=map(Path,sys.argv[1:])
(p/'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier':'local.fnmacinstaller.sessionprobe','CFBundleExecutable':'SessionProbe','CFBundlePackageType':'APPL','CFBundleVersion':'1'}))
(w/'entitlements.plist').write_bytes(plistlib.dumps({'com.apple.security.app-sandbox':True}))
PY
xcrun clang -O2 -fobjc-arc -isysroot "$SDK" -framework Foundation -framework Security "$ROOT/Tests/SessionProbe.m" -o "$WORK/native-probe"
xcrun vtool -set-build-version maccatalyst 13.1 27.0 -replace -output "$APP/Contents/MacOS/SessionProbe" "$WORK/native-probe"
codesign --force --sign - --entitlements "$WORK/entitlements.plist" "$APP"
PROBE="$APP/Contents/MacOS/SessionProbe"
ID="$(uuidgen)"
if "$PROBE" baseline "$ID"; then printf 'Expected the unadapted Catalyst keychain request to fail.\n';exit 1;fi
LIB="$ROOT/FnMacInstaller.app/Contents/Resources/Fortnite.app/Contents/Resources/FnMacMemoryCompat.dylib"
for action in missing add duplicate read attributes combined isolated protected sync no-broad-query update read-updated delete missing; do
    DYLD_INSERT_LIBRARIES="$LIB" "$PROBE" "$action" "$ID"
done
for action in local-add local-read local-delete; do
    DYLD_INSERT_LIBRARIES="$LIB" "$PROBE" "$action" "$ID"
done
for action in data-add data-read read duplicate delete missing; do
    DYLD_INSERT_LIBRARIES="$LIB" "$PROBE" "$action" "$ID"
done
printf 'BINARY_AND_STRING_IDENTITIES=PASS\n'
printf 'SESSION_STORAGE_ACROSS_PROCESSES=PASS\n'
