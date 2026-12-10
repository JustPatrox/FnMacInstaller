#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacBaseBypass.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
printf 'int fixture_value(void) { return 7; }\n' > "$WORK/fixture.c"
printf 'int main(void) { return 0; }\n' > "$WORK/game.c"
xcrun clang -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -install_name @rpath/Fixture.dylib "$WORK/fixture.c" -o "$WORK/Fixture.dylib"
xcrun clang -arch arm64 -mmacosx-version-min=13.1 -Wl,-headerpad,0x4000 "$WORK/game.c" -o "$WORK/Game"
python3 - "$ROOT" "$WORK" <<'PY'
from pathlib import Path
import shlex,subprocess,sys,shutil
root,work=map(Path,sys.argv[1:])
source=(root/'Sources/Installer.swift').read_text()
prefix=source.split('if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--supported-game-versions"')[0]
(work/'main.swift').write_text(prefix+'\n'+(root/'Tests/BaseBypassTests.swift').read_text())
line=next(x for x in (root/'BUILD.sh').read_text().splitlines() if x.startswith('xcrun swiftc') and 'Sources/InstallerChrome.swift' in x)
files=[str(root/x) for x in shlex.split(line) if x.startswith('Sources/') and x.endswith('.swift')]
subprocess.run(['xcrun','swiftc','-Onone','-module-cache-path',str(work/'cache'),*files,str(work/'main.swift'),'-o',str(work/'BaseBypassProbe')],check=True)
output=Path('/Users/zergeosystem/Documents/Codex/2026-12-06/busca-un-metodo-para-instalar-este/outputs/BaseBypass-2.1.1.noindex')
output.mkdir(parents=True,exist_ok=True)
shutil.copy2(work/'BaseBypassProbe',output/'BaseBypassProbe')
subprocess.run([str(work/'BaseBypassProbe'),str(work)],check=True)
PY
