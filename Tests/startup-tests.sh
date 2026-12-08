#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacStartupTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
APP="$WORK/StartupProbe.app"
mkdir -p "$APP/Contents/MacOS" "$WORK/cache"
cp "$ROOT/Tests/StartupOptionsTests.swift" "$WORK/main.swift"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.fnmacinstaller.fortnite</string><key>CFBundleExecutable</key><string>StartupProbe</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>
PLIST
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -target arm64-apple-macos13.1 -module-cache-path "$WORK/cache" "$ROOT/Sources/Options.swift" "$WORK/main.swift" -o "$APP/Contents/MacOS/StartupProbe"
codesign --force --sign - --timestamp=none "$APP"
"$APP/Contents/MacOS/StartupProbe"
