#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacInstallTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/InstallTests.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$ROOT/Sources/ReleaseUpdater.swift" "$ROOT/Sources/InstallTransaction.swift" "$ROOT/Sources/AdapterLoader.swift" "$WORK/main.swift" -o "$WORK/InstallTests"
"$WORK/InstallTests"
