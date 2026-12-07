#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacStoreTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
APP="$WORK/StoreProbe.app";mkdir -p "$APP/Contents/MacOS"
python3 - "$APP" <<'PY'
import sys,plistlib
from pathlib import Path
(Path(sys.argv[1])/'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier':'local.fnmacinstaller.storeprobe','CFBundleExecutable':'StoreProbe','CFBundlePackageType':'APPL','CFBundleVersion':'1'}))
PY
xcrun clang -O2 -fobjc-arc -isysroot "$(xcrun --show-sdk-path)" -framework Foundation "$ROOT/Tests/StoreProbe.m" -o "$APP/Contents/MacOS/StoreProbe"
codesign --force --sign - "$APP"
"$APP/Contents/MacOS/StoreProbe" baseline
DYLD_INSERT_LIBRARIES="$ROOT/FnMacInstaller.app/Contents/Resources/Fortnite.app/Contents/Resources/FnMacMemoryCompat.dylib" "$APP/Contents/MacOS/StoreProbe"
