from pathlib import Path
import re,subprocess,sys,tempfile
r=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parent.parent;source=(r/'Sources/InstallerChrome.swift').read_text()
part=source[source.index('enum LaunchPage:'):source.index('enum TransferScene')]
with tempfile.TemporaryDirectory(prefix='FnMacNavigation-') as d:
 p=Path(d);(p/'main.swift').write_text('import Foundation\n'+part+'\nprint("TABS="+LaunchPage.allCases.map{ $0.title }.joined(separator:"|"))\n')
 subprocess.run(['xcrun','swiftc',str(p/'main.swift'),'-o',str(p/'probe')],check=True)
 tabs=subprocess.check_output([str(p/'probe')],text=True).strip();print(tabs)
linked='Sources/AssetUpdate.swift' in (r/'BUILD.sh').read_text() or 'Sources/AssetUpdateView.swift' in (r/'BUILD.sh').read_text()
wired=any(x in (r/n).read_text() for n in ['Sources/InstallerChrome.swift','Sources/Installer.swift','Sources/InstallerPages.swift','Sources/InstallerProfilesUI.swift'] for x in ['.assets','AssetUpdateAssistant','AssetUpdateView','--preview-assets','"Update Assets"'])
print('ASSET_SERVICE_LINKED='+str(int(linked)))
okay=tabs=='TABS=Install Fortnite|Use my IPA|Settings' and not linked and not wired
print('UPDATE_ASSETS_REMOVED='+('PASS' if okay else 'FAIL'));sys.exit(0 if okay else 1)
