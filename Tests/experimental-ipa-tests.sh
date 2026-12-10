#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacExperimentalTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/ExperimentalIPATests.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$ROOT/Sources/ExperimentalIPA.swift" "$WORK/main.swift" -o "$WORK/Tests"
"$WORK/Tests"
