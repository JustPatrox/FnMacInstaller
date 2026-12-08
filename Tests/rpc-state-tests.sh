#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SOURCE="${1:-$ROOT/Sources/DiscordRPC.swift}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacRPCStateTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/RPCStateRegression.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$SOURCE" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe"
