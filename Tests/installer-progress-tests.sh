#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacProgressTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/InstallerProgressTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -module-cache-path "$WORK/cache" "$ROOT/Sources/InstallerProgress.swift" "$WORK/main.swift" -o "$WORK/Probe"
"$WORK/Probe" "$@"
