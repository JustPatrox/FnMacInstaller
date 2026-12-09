#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacFramePacing.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -Wall -Wextra -framework Foundation "$ROOT/Sources/FramePacing.m" "$ROOT/Sources/ProcessScope.m" "$ROOT/Tests/FramePacingProbe.m" -o "$WORK/probe"
"$WORK/probe"
