#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacScaleTest.XXXXXX")"
trap 'rm -r "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/InstallerScaleTests.swift" "$WORK/main.swift"
xcrun swiftc -O "$ROOT/Sources/InstallerScale.swift" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe"
