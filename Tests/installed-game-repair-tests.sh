#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacRepairTests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
printf 'int fixture_value(void) { return 7; }\n' > "$WORK/old.c"
printf 'int fixture_value(void) { return 8; }\n' > "$WORK/new.c"
printf 'int main(void) { return 0; }\n' > "$WORK/game.c"
xcrun clang -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -install_name @rpath/Fixture.dylib "$WORK/old.c" -o "$WORK/Old.dylib"
xcrun clang -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -install_name @rpath/Fixture.dylib "$WORK/new.c" -o "$WORK/New.dylib"
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -Wl,-headerpad,0x4000 "$WORK/game.c" -o "$WORK/Game"
cp "$WORK/Game" "$WORK/Wrapper"
python3 - "$ROOT" "$WORK" <<'PY'
from pathlib import Path
import shlex,subprocess,sys
root,work=map(Path,sys.argv[1:])
source=(root/'Sources/Installer.swift').read_text()
prefix=source.split('if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--supported-game-versions"')[0]
(work/'main.swift').write_text(prefix+'\n'+(root/'Tests/InstalledGameRepairTests.swift').read_text())
line=next(x for x in (root/'BUILD.sh').read_text().splitlines() if x.startswith('xcrun swiftc') and 'Sources/InstallerChrome.swift' in x)
files=[str(root/x) for x in shlex.split(line) if x.startswith('Sources/') and x.endswith('.swift')]
subprocess.run(['xcrun','swiftc','-Onone','-module-cache-path',str(work/'cache'),*files,str(work/'main.swift'),'-o',str(work/'RepairProbe')],check=True)
subprocess.run([str(work/'RepairProbe'),str(work),str(root)],check=True)
PY
