#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacOptionalTest.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
printf 'int fnmac_optional_fixture(void) { return 7; }\n' > "$WORK/harmless.c"
xcrun clang -arch arm64 -dynamiclib -mmacosx-version-min=13.1 "$WORK/harmless.c" -o "$WORK/Harmless.dylib"
cp "$ROOT/Tests/OptionalDylibsTests.swift" "$WORK/main.swift"
xcrun swiftc -O "$ROOT/Sources/ReleaseUpdater.swift" "$ROOT/Sources/AdapterLoader.swift" "$ROOT/Sources/OptionalDylibs.swift" "$WORK/main.swift" -o "$WORK/probe"
"$WORK/probe" "$WORK/Harmless.dylib"
