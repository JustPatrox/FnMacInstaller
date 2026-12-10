#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDiagnosticTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/GameDiagnosticsTests.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$ROOT/Sources/GameDiagnostics.swift" "$WORK/main.swift" -o "$WORK/Tests"
"$WORK/Tests"
cp "$ROOT/Tests/DiagnosticScenario.swift" "$WORK/main.swift"
xcrun swiftc -O -module-cache-path "$WORK/cache" "$ROOT/Sources/GameDiagnostics.swift" "$WORK/main.swift" -o "$WORK/Scenario"
"$WORK/Scenario" "${1:-$WORK/Reports}"
