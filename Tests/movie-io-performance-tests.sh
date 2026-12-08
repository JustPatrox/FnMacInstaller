#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacMovieIO.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -D MOVIE_IO_FIX -I "$ROOT/Sources" -framework Foundation "$ROOT/Tests/MovieIOPerformanceProbe.m" -o "$WORK/probe"
"$WORK/probe"
