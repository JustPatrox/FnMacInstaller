#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacOptionsTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
cp "$ROOT/Tests/OptionsTests.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -module-cache-path "$WORK/cache" "$ROOT/Sources/Options.swift" "$WORK/main.swift" -o "$WORK/OptionsTests"
"$WORK/OptionsTests"
xcrun clang -arch arm64 -O2 -fobjc-arc -framework AppKit "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Tests/TitleBarProbe.m" -o "$WORK/TitleBarProbe"
"$WORK/TitleBarProbe"
xcrun clang -arch arm64 -O2 -fobjc-arc -framework AppKit "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Tests/TitleBarStabilityProbe.m" -o "$WORK/TitleBarStabilityProbe"
"$WORK/TitleBarStabilityProbe"
xcrun clang -arch arm64 -O2 -fobjc-arc -framework AppKit -framework QuartzCore "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Tests/TitleBarPerformanceProbe.m" -o "$WORK/TitleBarPerformanceProbe"
"$WORK/TitleBarPerformanceProbe" --optimized
xcrun clang -arch arm64 -O2 -fobjc-arc -framework AppKit "$ROOT/Sources/TitleBarCompat.m" "$ROOT/Tests/OverlayTitleBarProbe.m" -o "$WORK/OverlayTitleBarProbe"
"$WORK/OverlayTitleBarProbe"
"$ROOT/FnMacInstaller.app/Contents/MacOS/FnMacInstaller" --ui-layout-check
