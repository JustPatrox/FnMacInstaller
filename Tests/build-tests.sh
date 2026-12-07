#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacBuildTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/BuildSupportTests.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$ROOT/Sources/SupportedBuilds.swift" "$WORK/main.swift" -o "$WORK/BuildSupportTests"
"$WORK/BuildSupportTests"
