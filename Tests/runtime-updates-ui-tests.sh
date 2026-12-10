#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
python3 - "$ROOT" <<'PY'
from pathlib import Path
import shlex,subprocess,sys,tempfile
root=Path(sys.argv[1])
with tempfile.TemporaryDirectory(prefix='FnMacRuntimeUI.') as tmp:
 work=Path(tmp)
 source=(root/'Sources/Installer.swift').read_text()
 prefix=source.split('if CommandLine.arguments.count == 2 && CommandLine.arguments[1] == "--supported-game-versions"')[0]
 (work/'main.swift').write_text(prefix+'\n'+(root/'Tests/RuntimeUpdatesUITests.swift').read_text())
 line=next(x for x in (root/'BUILD.sh').read_text().splitlines() if x.startswith('xcrun swiftc') and 'Sources/InstallerChrome.swift' in x)
 files=[str(root/x) for x in shlex.split(line) if x.startswith('Sources/') and x.endswith('.swift')]
 subprocess.run(['xcrun','swiftc','-Onone','-module-cache-path',str(work/'cache'),*files,str(work/'main.swift'),'-o',str(work/'RuntimeUI')],check=True)
 subprocess.run([str(work/'RuntimeUI'),str(work)],check=True)
PY
