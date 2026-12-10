#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDisclosureTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/InstallerDisclosureTests.swift" "$WORK/main.swift"
xcrun swiftc -O "$ROOT/Sources/InstallerScale.swift" "$ROOT/Sources/InstallerDisclosure.swift" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe"
