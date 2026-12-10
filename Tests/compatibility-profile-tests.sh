#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacProfilesTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
SDK="$(xcrun --show-sdk-path)"
cp "$ROOT/Tests/CompatibilityProfileTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$SDK" -module-cache-path "$WORK/cache" "$ROOT/Sources/Options.swift" "$WORK/main.swift" -o "$WORK/Profiles"
"$WORK/Profiles"
printf 'int main(void) { return 0; }\n' > "$WORK/fixture.c"
xcrun clang -arch arm64 -Wl,-headerpad,0x4000 "$WORK/fixture.c" -o "$WORK/fixture"
cp "$ROOT/Tests/CompatibilityRuntimeTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$SDK" -module-cache-path "$WORK/cache" "$ROOT/Sources/ReleaseUpdater.swift" "$ROOT/Sources/InstallTransaction.swift" "$ROOT/Sources/AdapterLoader.swift" "$ROOT/Sources/CompatibilityRuntime.swift" "$ROOT/Sources/Options.swift" "$WORK/main.swift" -o "$WORK/Transactions"
"$WORK/Transactions" "$ROOT" "$WORK/fixture"
printf 'COMPATIBILITY_PROFILES=PASS\n'
