#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
MODE="${1:-modified}"
BROKER="${2:-$ROOT/Sources/SessionBroker.swift}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacDiscoveryTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -O2 -fobjc-arc -framework Foundation "$ROOT/Tests/DiscoveryPublisher.m" -o "$WORK/publisher"
xcrun clang -O2 -fobjc-arc -framework Foundation -c "$ROOT/Sources/SessionDiscovery.m" -o "$WORK/discovery.o"
xcrun clang -O2 -fobjc-arc -Wno-deprecated-declarations -c "$ROOT/Sources/SessionStore.m" -o "$WORK/store.o"
cp "$ROOT/Tests/DiscoveryTests.swift" "$WORK/main.swift"
FLAGS="";if [ "$MODE" = baseline ];then FLAGS="-D BASELINE";fi
xcrun swiftc -O $FLAGS -module-cache-path "$WORK/cache" -import-objc-header "$ROOT/Sources/SessionStore.h" "$BROKER" "$WORK/store.o" "$WORK/discovery.o" "$WORK/main.swift" -framework Security -o "$WORK/discovery-tests"
"$WORK/discovery-tests" "$WORK/publisher"

xcrun clang -O2 -fobjc-arc -Wno-nullability-completeness -framework Foundation "$ROOT/Tests/NamedContainerDiscoveryProbe.m" -o "$WORK/named-probe"
"$WORK/named-probe"
