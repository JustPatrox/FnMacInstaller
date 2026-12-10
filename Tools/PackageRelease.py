#!/usr/bin/env python3
"""Build signed update assets locally. The private signing key is never uploaded."""
import argparse, hashlib, json, os, plistlib, re, shutil, subprocess, tempfile
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--key',required=True,type=Path);p.add_argument('--out',required=True,type=Path);a=p.parse_args()
r=Path(__file__).resolve().parent.parent;app=r/'FnMacInstaller.app';out=a.out.resolve();out.mkdir(parents=True,exist_ok=True)
info=plistlib.loads((app/'Contents/Info.plist').read_bytes());v=info['CFBundleShortVersionString'];build=int(info['CFBundleVersion'])
versions=json.loads(subprocess.check_output([str(app/'Contents/MacOS/FnMacInstaller'),'--supported-game-versions'],text=True))
if not isinstance(versions,list) or not 0<len(versions)<=64 or len(set(versions))!=len(versions) or not all(isinstance(x,str) and re.fullmatch(r'\d+(?:\.\d+){1,3}',x) for x in versions):raise SystemExit('Invalid supported-game-version export.')
def run(*args):subprocess.run([str(x) for x in args],check=True)
run('/usr/bin/codesign','--verify','--deep','--strict',app)
with tempfile.TemporaryDirectory(prefix='FnMacRelease-') as tmp:
 t=Path(tmp);sign=t/'Sign'
 run('xcrun','swiftc','-O','-sdk',subprocess.check_output(['xcrun','--show-sdk-path'],text=True).strip(),r/'Tools/Sign.swift','-o',sign)
 installer=out/f'FnMacInstaller-{v}.zip'
 run('/usr/bin/ditto','-c','-k','--keepParent',app,installer)
 root=t/'FnMacCompatibility';root.mkdir();template=app/'Contents/Resources/Fortnite.app'
 files={'Fortnite':template/'Contents/MacOS/Fortnite',**{n:template/'Contents/Resources'/n for n in ['FnMacMemoryCompat.dylib','FnMacFrameCompat.dylib','FnMacAudioCompat.dylib','UpdatePublicKey.bin']}}
 for name,source in files.items():shutil.copyfile(source,root/name)
 for name in files:
  if name!='UpdatePublicKey.bin':
   (root/name).chmod(0o755)
   run('/usr/bin/codesign','--force','--sign','-','--timestamp=none',root/name)
 # Keep the legacy field for old 44.00 clients; new clients use the explicit list.
 legacy='44.00' if '44.00' in versions else versions[0]
 (root/'Metadata.plist').write_bytes(plistlib.dumps({'Build':build,'Version':v,'GameVersion':legacy,'SupportedGameVersions':versions,'CompatibilityProfilesSchema':3}))
 compat=out/f'FnMacCompatibility-{v}.zip';run('/usr/bin/ditto','-c','-k','--keepParent',root,compat)
 def payload(file):return {'name':file.name,'size':file.stat().st_size,'sha256':hashlib.sha256(file.read_bytes()).hexdigest()}
 manifest={'schema':1,'repository':'JustPatrox/FnMacInstaller','version':v,'build':build,'installer':payload(installer),'compatibility':payload(compat)}
 mf=out/'update-manifest.json';sig=out/'update-manifest.sig'
 mf.write_text(json.dumps(manifest,sort_keys=True,indent=2)+'\n')
 run(sign,'--sign',a.key.resolve(),mf,sig)
 trusted=[r/'Assets'/n for n in ['UpdatePublicKey.bin','UpdatePublicKey-macbook.bin']]
 if not any(subprocess.run([str(sign),'--verify',str(k),str(mf),str(sig)],capture_output=True).returncode==0 for k in trusted):raise SystemExit('UPDATE_MANIFEST_SIGNATURE=INVALID: the signing key matches no trusted update key.')
 print('UPDATE_MANIFEST_SIGNATURE=VALID')
print(f'RELEASE_ASSETS_OK version={v} build={build}')
