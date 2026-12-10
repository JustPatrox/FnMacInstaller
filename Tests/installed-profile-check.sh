#!/bin/sh
# Operates only on a private APFS clone, never starts or modifies the installed game.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
SOURCE="${1:?Usage: installed-profile-check.sh /path/to/Fortnite.app}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacInstalledProfile.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
/bin/cp -cR "$SOURCE" "$WORK/Fortnite.app"
python3 - "$SOURCE" "$WORK/before.json" <<'PY'
from pathlib import Path
import hashlib,json,plistlib,sys
app=Path(sys.argv[1]); game=app/'Contents/Resources/Fortnite.app';info=plistlib.loads((game/'Info.plist').read_bytes());exe=game/info['CFBundleExecutable']
h=hashlib.sha256()
with exe.open('rb') as f:
 for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
Path(sys.argv[2]).write_text(json.dumps({'executable':exe.name,'sha256':h.hexdigest()}))
print('INSTALLED_ORIGINAL_GAME_SHA256='+h.hexdigest())
PY
cp "$ROOT/Tests/InstalledProfileProbe.swift" "$WORK/main.swift"
xcrun swiftc -O -sdk "$(xcrun --show-sdk-path)" -module-cache-path "$WORK/cache" "$ROOT/Sources/ReleaseUpdater.swift" "$ROOT/Sources/InstallTransaction.swift" "$ROOT/Sources/AdapterLoader.swift" "$ROOT/Sources/CompatibilityRuntime.swift" "$WORK/main.swift" -o "$WORK/Probe"
"$WORK/Probe" "$WORK/Fortnite.app" "$ROOT/FnMacInstaller.app/Contents/Resources/Fortnite.app"
python3 - "$SOURCE" "$WORK/Fortnite.app" "$WORK/before.json" <<'PY'
from pathlib import Path
import hashlib,json,sys
before=json.loads(Path(sys.argv[3]).read_text())
for a in sys.argv[1:3]:
 h=hashlib.sha256()
 with (Path(a)/'Contents/Resources/Fortnite.app'/before['executable']).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 assert h.hexdigest()==before['sha256']
print('INSTALLED_AND_CLONED_GAME_BINARY_UNCHANGED=PASS')
PY
/usr/bin/codesign --verify --deep --strict "$WORK/Fortnite.app"
printf 'INSTALLED_COPY_SIGNATURE=PASS\nREAL_GAME_PROFILE_MIGRATION=PASS\n'
