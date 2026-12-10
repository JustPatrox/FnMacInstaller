#!/usr/bin/env python3
import argparse, hashlib, json, re, subprocess, tempfile
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('--version',required=True)
p.add_argument('--executable',required=True,type=Path)
p.add_argument('--key',required=True,type=Path)
a=p.parse_args()
r=Path(__file__).resolve().parent.parent
if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,3}',a.version) or len(a.version)>32:raise SystemExit('Invalid game version.')
if not a.executable.is_file() or a.executable.is_symlink():raise SystemExit('Use the original executable from an independently tested IPA.')
with a.executable.open('rb') as source:h=hashlib.file_digest(source,'sha256').hexdigest()
path=r/'TestedIPAs/registry.json'
original=path.read_bytes()
manifest=json.loads(original)
previous=manifest['revision']
if not isinstance(previous,int) or not 0<=previous<1_000_000_000 or manifest.get('schema')!=1:raise SystemExit('Invalid existing registry revision/schema.')
if not isinstance(manifest.get('builds'),dict) or not manifest['builds']:raise SystemExit('Invalid existing registry builds.')
for version,hashes in manifest['builds'].items():
 if not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,3}',version) or len(version)>32 or not isinstance(hashes,list) or not hashes or len(hashes)!=len(set(hashes)) or any(not isinstance(h,str) or not re.fullmatch(r'[0-9a-f]{64}',h) for h in hashes):raise SystemExit('Invalid existing version/hash entries.')
if h in manifest['builds'].get(a.version,[]):raise SystemExit('This version/hash pair is already listed.')
manifest['revision']+=1
manifest['builds'].setdefault(a.version,[]).append(h)
if manifest['schema']!=1 or len(manifest['builds'])>128 or sum(map(len,manifest['builds'].values()))>2048:raise SystemExit('Registry limits exceeded.')
data=(json.dumps(manifest,sort_keys=True,indent=2)+'\n').encode()
with tempfile.TemporaryDirectory(prefix='FnMacTestedIPA-sign-') as folder:
 work=Path(folder);tool=work/'Sign';staged=work/'registry.json';sig=work/'registry.sig';staged.write_bytes(data)
 subprocess.run(['xcrun','swiftc','-O',str(r/'Tools/Sign.swift'),'-o',str(tool)],check=True)
 if previous>0:
  prior=work/'previous.json';prior.write_bytes(original)
  oldsig=r/f"TestedIPAs/signatures/{previous}.sig"
  if not oldsig.is_file() or not any(subprocess.run([str(tool),'--verify',str(r/'Assets'/key),str(prior),str(oldsig)],capture_output=True).returncode==0 for key in ['UpdatePublicKey.bin','UpdatePublicKey-macbook.bin']):raise SystemExit('Existing registry signature is invalid.')
 subprocess.run([str(tool),'--sign',str(a.key.resolve()),str(staged),str(sig)],check=True)
 if not any(subprocess.run([str(tool),'--verify',str(r/'Assets'/key),str(staged),str(sig)],capture_output=True).returncode==0 for key in ['UpdatePublicKey.bin','UpdatePublicKey-macbook.bin']):raise SystemExit('Signature matches no trusted public key.')
 target=r/f"TestedIPAs/signatures/{manifest['revision']}.sig"
 if target.exists():raise SystemExit('Signature revision already exists.')
 target.write_bytes(sig.read_bytes());path.write_bytes(data)
print('TESTED_IPA_REVISION='+str(manifest['revision']))
print('EXECUTABLE_SHA256='+h)
print('No installer release/version was changed. Review the diff and commit the registry and new signature together.')
