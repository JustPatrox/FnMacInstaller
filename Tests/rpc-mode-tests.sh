#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
MODE="${1:-modified}"
SOURCE="${2:-$ROOT/Sources/DiscordRPC.swift}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacRPCModeTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/RPCModeRegression.swift" "$WORK/main.swift"
FLAGS="";if [ "$MODE" = modified ];then FLAGS="-D FIXED_RPC";fi
xcrun swiftc -O $FLAGS -module-cache-path "$WORK/cache" "$SOURCE" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe"
