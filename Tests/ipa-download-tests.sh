#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDownloadTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/IPADownloadTests.swift" "$WORK/main.swift"
xcrun swiftc -module-cache-path "$WORK/cache" "$ROOT/Sources/IPADownload.swift" "$WORK/main.swift" -o "$WORK/test"
"$WORK/test"
