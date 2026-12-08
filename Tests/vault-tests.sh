#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SOURCE="${1:-$ROOT/Sources/SessionStore.m}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacVaultTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -O2 -fobjc-arc -Wno-deprecated-declarations -I "$ROOT/Sources" -DSESSION_STORE_SOURCE=\"$SOURCE\" -framework Foundation -framework Security "$ROOT/Tests/SessionVaultProbe.m" -o "$WORK/probe"
"$WORK/probe"
