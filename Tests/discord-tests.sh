#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDiscordTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/DiscordTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -module-cache-path "$WORK/cache" "$ROOT/Sources/DiscordRPC.swift" "$WORK/main.swift" -o "$WORK/DiscordTests"
"$WORK/DiscordTests"
python3 "$ROOT/Tests/discord-mock.py" "$WORK/DiscordTests"
