#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacSessionTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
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
HOME_DIR="$("$PROBE" home "$ID")"
OTHER="$WORK/SessionProbe-B.app"
/usr/bin/ditto "$APP" "$OTHER"
/usr/libexec/PlistBuddy -c 'Set CFBundleVersion 2' "$OTHER/Contents/Info.plist"
codesign --force --sign - --entitlements "$WORK/entitlements.plist" "$OTHER"
FIRST="$(codesign -dv --verbose=4 "$APP" 2>&1 | sed -n 's/^CDHash=//p')"
SECOND="$(codesign -dv --verbose=4 "$OTHER" 2>&1 | sed -n 's/^CDHash=//p')"
[ -n "$FIRST" ] && [ -n "$SECOND" ] && [ "$FIRST" != "$SECOND" ]
printf 'DIFFERENT_CLIENT_CODE_HASHES=CONFIRMED\n'
xcrun clang -O2 -arch arm64 -fobjc-arc -Wno-deprecated-declarations -DFNMAC_SESSION_TEST_SERVICE=\"local.fnmacinstaller.sessionfixture.$ID\" -isysroot "$SDK" -c "$ROOT/Sources/SessionStore.m" -o "$WORK/SessionStore.o"
cp "$ROOT/Tests/SessionBrokerTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$SDK" -module-cache-path "$WORK/cache" -import-objc-header "$ROOT/Sources/SessionStore.h" "$ROOT/Sources/SessionBroker.swift" "$WORK/SessionStore.o" "$WORK/main.swift" -framework Security -o "$WORK/SessionBrokerTests"
"$WORK/SessionBrokerTests" "$PROBE" "$LIB" "$ID" "$HOME_DIR" "$OTHER/Contents/MacOS/SessionProbe"
RESTART_ID="$(uuidgen)"
FNMAC_NATIVE_TEST_MODE=seed "$WORK/SessionBrokerTests" "$PROBE" "$LIB" "$RESTART_ID" "$HOME_DIR" "$OTHER/Contents/MacOS/SessionProbe"
FNMAC_NATIVE_TEST_MODE=resume "$WORK/SessionBrokerTests" "$PROBE" "$LIB" "$RESTART_ID" "$HOME_DIR" "$OTHER/Contents/MacOS/SessionProbe"
xcrun clang -O2 -arch arm64 -fobjc-arc -Wno-deprecated-declarations -framework Foundation -framework Security "$ROOT/Sources/SessionDiscovery.m" "$ROOT/Tests/SessionPromptProbe.m" -o "$WORK/SessionPromptProbe"
"$WORK/SessionPromptProbe"
xcrun clang -O2 -arch arm64 -fobjc-arc -Wno-deprecated-declarations -framework Foundation -framework Security "$ROOT/Tests/SessionCancelProbe.m" -o "$WORK/SessionCancelProbe"
"$WORK/SessionCancelProbe"
xcrun clang -O2 -arch arm64 -fobjc-arc -Wno-deprecated-declarations -framework Foundation -framework Security "$ROOT/Tests/SessionMemoProbe.m" -o "$WORK/SessionMemoProbe"
"$WORK/SessionMemoProbe"
