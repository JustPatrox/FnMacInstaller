#!/usr/bin/env python3
"""Begin one release cycle; subsequent unpublished edits keep its version/build."""
import argparse
import json
import plistlib
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def version(value):
    if not isinstance(value, str) or not re.fullmatch(r'\d+\.\d+\.\d+', value):
        raise ValueError('Expected a MAJOR.MINOR.PATCH version.')
    return tuple(map(int, value.split('.')))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--published-tag', help='An already verified published tag; also used by offline fixture tests.')
    args = parser.parse_args()
    infos = [plistlib.loads((ROOT / path).read_bytes()) for path in
             ['Resources/Installer-Info.plist', 'Resources/Fortnite-Info.plist']]
    current = infos[0]['CFBundleShortVersionString']
    build = int(infos[0]['CFBundleVersion'])
    if any((x['CFBundleShortVersionString'], int(x['CFBundleVersion'])) != (current, build) for x in infos):
        raise ValueError('Installer/runtime version metadata differs. Reconcile it before starting a release cycle.')
    if args.published_tag:
        tag = args.published_tag
    else:
        request = urllib.request.Request('https://api.github.com/repos/JustPatrox/FnMacInstaller/releases/latest',
                                         headers={'User-Agent': 'FnMacInstaller-VersionWorkflow', 'Cache-Control': 'no-cache'})
        with urllib.request.urlopen(request, timeout=20) as response:
            data = response.read(256 * 1024 + 1)
        if len(data) > 256 * 1024:
            raise ValueError('Release response is too large.')
        release = json.loads(data)
        if release.get('draft') or release.get('prerelease'):
            raise ValueError('Expected a published stable release.')
        tag = release['tag_name']
    published = version(tag[1:] if tag.startswith('v') else tag)
    working = version(current)
    if working < published:
        raise ValueError('Published release is newer than this checkout. Sync source/version metadata first.')
    if working > published:
        print(f'VERSION_HELD={current} BUILD={build}; pending publication')
        return
    next_version = '.'.join(map(str, (working[0], working[1], working[2] + 1)))
    subprocess.run([sys.executable, str(ROOT / 'Tools/SetVersion.py'), next_version, str(build + 1)], check=True)
    print(f'RELEASE_CYCLE_STARTED={next_version} BUILD={build + 1}; held until publication')


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('Version preparation did not complete: ' + str(error), file=sys.stderr)
        raise SystemExit(1)
