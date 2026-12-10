#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacAssetTests.XXXXXX")"
trap 'rm -r "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/AssetUpdateTests.swift" "$WORK/main.swift"
xcrun swiftc -O "$ROOT/Sources/IPADownload.swift" "$ROOT/Sources/AssetUpdate.swift" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe"
cp "$ROOT/Tests/AssetLogReaderTests.swift" "$WORK/main.swift"
xcrun swiftc -O "$ROOT/Sources/IPADownload.swift" "$ROOT/Sources/AssetUpdate.swift" "$WORK/main.swift" -o "$WORK/log-probe"
"$WORK/log-probe"
