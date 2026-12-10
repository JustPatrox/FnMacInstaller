#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacSessionConnect.XXXXXX")"
trap 'rm -r "$WORK"' EXIT HUP INT TERM
xcrun clang -O2 -fobjc-arc -Wno-deprecated-declarations -Wno-nullability-completeness -framework Foundation -framework Security -DCONNECT_GRACE_FIX "$ROOT/Tests/SessionConnectProbe.m" -o "$WORK/probe"
"$WORK/probe"
"$WORK/probe" --startup
