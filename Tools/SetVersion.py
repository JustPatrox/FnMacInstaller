#!/usr/bin/env python3
import plistlib,re,sys
from pathlib import Path
if len(sys.argv)!=3 or not re.fullmatch(r'\d+\.\d+\.\d+',sys.argv[1]) or not sys.argv[2].isdigit():raise SystemExit('Usage: SetVersion.py MAJOR.MINOR.PATCH BUILD')
r=Path(__file__).resolve().parent.parent;version=sys.argv[1];build=int(sys.argv[2])
for file in ['Resources/Installer-Info.plist','Resources/Fortnite-Info.plist']:
 p=r/file;info=plistlib.loads(p.read_bytes())
 if build<=int(info['CFBundleVersion']):raise SystemExit('Build must increase; no downgrade/reused build.')
for file in ['Resources/Installer-Info.plist','Resources/Fortnite-Info.plist']:
 p=r/file;info=plistlib.loads(p.read_bytes());info['CFBundleShortVersionString']=version;info['CFBundleVersion']=str(build);p.write_bytes(plistlib.dumps(info))
p=r/'Sources/Installer.swift';p.write_text(re.sub(r'FnMacInstaller [0-9.]+ —',f'FnMacInstaller {version} —',p.read_text()))
p=r/'README.md'
if p.exists():
 s=p.read_text();s=re.sub(r'<!-- working-version -->.*?<!-- /working-version -->',
     f'<!-- working-version -->\nWorking version: **{version}**, internal build **{build}**.\n<!-- /working-version -->',s,flags=re.S)
 p.write_text(s)
print(f'VERSION={version} BUILD={build}')
