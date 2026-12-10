#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacInstallerUpdateTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/InstallerUpdatePreferencesTests.swift" "$WORK/main.swift"
xcrun swiftc -module-cache-path "$WORK/cache" "$ROOT/Sources/InstallerUpdatePreferences.swift" "$WORK/main.swift" -o "$WORK/test"
"$WORK/test"
