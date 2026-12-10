#!/usr/bin/env python3
"""Offline fixture tests; published tags here are simulated, never uploaded."""
import hashlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

repo = Path(__file__).resolve().parent.parent
with tempfile.TemporaryDirectory(prefix='FnMacVersionCycle-', suffix='.noindex') as temporary:
    root = Path(temporary)
    for name in ['Tools', 'Resources', 'Sources']:
        (root / name).mkdir()
    for name in ['BeginChange.py', 'SetVersion.py']:
        shutil.copy2(repo / 'Tools' / name, root / 'Tools' / name)
    for name in ['Installer-Info.plist', 'Fortnite-Info.plist']:
        (root / 'Resources' / name).write_bytes(plistlib.dumps({'CFBundleShortVersionString': '2.0.1', 'CFBundleVersion': '38'}))
    (root / 'Sources/Installer.swift').write_text('let report="FnMacInstaller 2.0.1 — compatibility preparation"\n')
    (root / 'README.md').write_text('<!-- working-version -->\nWorking version: **2.0.1**, internal build **38**.\n<!-- /working-version -->\n')

    def call(tag, status=0):
        result = subprocess.run([sys.executable, str(root / 'Tools/BeginChange.py'), '--published-tag', tag], capture_output=True, text=True)
        assert result.returncode == status, result.stdout + result.stderr
        return result

    def check(version, build):
        for name in ['Installer-Info.plist', 'Fortnite-Info.plist']:
            info = plistlib.loads((root / 'Resources' / name).read_bytes())
            assert (info['CFBundleShortVersionString'], info['CFBundleVersion']) == (version, str(build))
        assert 'FnMacInstaller ' + version + ' —' in (root / 'Sources/Installer.swift').read_text()
        assert f'**{version}**, internal build **{build}**' in (root / 'README.md').read_text()

    def hashes():
        return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in root.rglob('*') if p.is_file()}

    call('v2.0.1'); check('2.0.2', 39)
    print('FIRST_CHANGE_STARTS_202_39=PASS')
    before = hashes(); call('v2.0.1'); assert hashes() == before
    print('REPEATED_UNPUBLISHED_CHANGE_IS_BYTE_IDENTICAL=PASS')
    with (root / 'Sources/Installer.swift').open('a') as file:
        file.write('// another pending requested change\n')
    before = hashes(); call('v2.0.1'); assert hashes() == before; check('2.0.2', 39)
    print('SOURCE_EDITS_KEEP_PENDING_VERSION_AND_BUILD=PASS')
    call('v2.0.2'); check('2.0.3', 40)
    print('NEXT_CHANGE_AFTER_SIMULATED_PUBLICATION_STARTS_203_40=PASS')
    before = hashes(); call('v2.0.2'); assert hashes() == before
    print('NEXT_CYCLE_ALSO_HELD_UNTIL_PUBLICATION=PASS')
    before = hashes(); call('../bad', 1); assert hashes() == before
    print('MALFORMED_RELEASE_TAG_NO_CHANGES=PASS')
    before = hashes(); call('v9.0.0', 1); assert hashes() == before
    print('NEWER_REMOTE_VERSION_REQUIRES_SYNC=PASS')
    path = root / 'Resources/Fortnite-Info.plist'
    info = plistlib.loads(path.read_bytes()); info['CFBundleVersion'] = '41'; path.write_bytes(plistlib.dumps(info))
    before = hashes(); call('v2.0.3', 1); assert hashes() == before
    print('MISMATCHED_INSTALLER_RUNTIME_NO_PARTIAL_BUMP=PASS')
    assert not (root / '.git').exists()
    print('OFFLINE_TESTS_CREATE_NO_TAGS_OR_RELEASES=PASS')
print('VERSION_CYCLE_TESTS=PASS')
