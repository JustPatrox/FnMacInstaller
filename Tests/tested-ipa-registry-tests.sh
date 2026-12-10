#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacRegistryTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/TestedIPARegistryTests.swift" "$WORK/main.swift"
xcrun swiftc -Onone "$ROOT/Sources/SupportedBuilds.swift" "$WORK/main.swift" -o "$WORK/tests"
"$WORK/tests" "$WORK"
