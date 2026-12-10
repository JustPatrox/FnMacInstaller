#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/FnMacMovieTests.XXXXXX")"
trap 'rm -rf "$W"' EXIT HUP INT TERM
APP="$W/Fixture.app"
python3 - "$W" <<'PY'
import pathlib,sys,plistlib
w=pathlib.Path(sys.argv[1]);a=w/'Fixture.app';m=a/'cookeddata/fortnitegame/content/movies/brightcalm';m.mkdir(parents=True)
(a/'Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier':'com.epicgames.FortniteGame','CFBundleExecutable':'Probe','CFBundlePackageType':'APPL'}))
for n in ['loadingintrowipe.bk2','crloadingscreen_proto.bk2','loadingoutrowipe.bk2']:(m/n).write_bytes(b'KB2nfixture-not-a-decoding-test')
(w/'CWD/a/b/c').mkdir(parents=True);(w/'CWD/a/b/c/local.bk2').write_bytes(b'KB2noriginal')
(w/'Home/Documents').mkdir(parents=True)
PY
xcrun clang -arch arm64 -O2 "$ROOT/Tests/MoviePathProbe.c" -o "$APP/Probe"
codesign --force --sign - --timestamp=none "$APP"
xcrun clang -arch arm64 -O2 -dynamiclib "$ROOT/Tests/Support/RebindingFixture.c" "$ROOT/Tests/Support/fishhook.c" -o "$W/RebindingFixture.dylib"
codesign --force --sign - --timestamp=none "$W/RebindingFixture.dylib"
LIB="$ROOT/FnMacInstaller.app/Contents/Resources/Fortnite.app/Contents/Resources/FnMacAudioCompat.dylib"
cd "$W/CWD/a/b/c"
set +e
"$APP/Probe" > "$W/baseline.log" 2>&1; B=$?
set -e
[ "$B" = 1 ]
grep -q 'ABSOLUTE_ENGINE_MOVIE_READ=FAIL' "$W/baseline.log"
# Classic must restore original missing-movie behavior, while preserving normal I/O.
set +e
env CFFIXED_USER_HOME="$W/Home" FNMAC_CONTINUE_RUN=0 DYLD_INSERT_LIBRARIES="$LIB" "$APP/Probe" > "$W/classic.log" 2>&1; C=$?
set -e
[ "$C" = 1 ]
grep -q 'OPEN_MOVIE_READ=FAIL' "$W/classic.log"
grep -q 'ABSOLUTE_ENGINE_MOVIE_READ=FAIL' "$W/classic.log"
grep -q 'EXISTING_FILE_UNCHANGED=PASS' "$W/classic.log"
printf 'CLASSIC_PROFILE_MOVIE_FALLBACK_DISABLED=PASS\n'
env CFFIXED_USER_HOME="$W/Home" FNMAC_CONTINUE_RUN=1 DYLD_INSERT_LIBRARIES="$LIB" "$APP/Probe"
env CFFIXED_USER_HOME="$W/Home" FNMAC_TEST_EXPECT_REBINDING=1 DYLD_INSERT_LIBRARIES="$W/RebindingFixture.dylib:$LIB" "$APP/Probe"
env CFFIXED_USER_HOME="$W/Home" FNMAC_MOVIE_DIAGNOSTICS=1 DYLD_INSERT_LIBRARIES="$LIB" "$APP/Probe"
printf 'MOVIE_PATH_AND_REBINDING_TESTS=PASS\n'
