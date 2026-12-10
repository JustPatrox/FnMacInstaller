#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacLegacyChrome.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -O2 -fobjc-arc -framework AppKit "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Tests/LegacyChromeProbe.m" -o "$WORK/Probe"
FNMAC_TITLEBAR_POLICY=overlay "$WORK/Probe"
FNMAC_TITLEBAR_POLICY=legacy-native "$WORK/Probe"
FNMAC_TITLEBAR_POLICY=unknown "$WORK/Probe"
