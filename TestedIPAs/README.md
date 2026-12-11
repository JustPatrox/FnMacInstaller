# Tested IPAs

The authoritative list is [`registry.json`](registry.json). Each entry is an **exact original executable SHA-256 paired with the exact Fortnite version**, not the ZIP/IPA hash or its filename. A renamed IPA does not become trusted.

Revision 1 contains the seven previously validated identities plus the updated **44.00.1 KBM (3)** executable:

`41587351ec7fe91b5fb3233044e7b071667d49b4c1453fd3b2c705f7009cccbd`

“Tested” here means verified installer preparation, not a guarantee of gameplay, server availability or performance on every Mac. The new KBM identity was read directly from the public catalog archive, ZIP CRC-checked and validated with the current structural/unique patch-location checks on a separate copy.

Revision 2 adds **44.00.1 Regular (3)**, independently read from the catalog archive and ZIP CRC-checked. Its exact executable hash is `89f7b7dc6588e2042d8d6ae9e130e00e2aeafb1931972151e014896f52b7dfff`. The unique-location structural patch path and signed-registry preparation check pass on separate copies. This does not assert gameplay testing on every Mac.

Revision 3 adds **44.00.1 Tweaked (3)**: `d8afb79f3138765f46a2862443ee51667b70ce35b8f3d44ccba6bb8920a93349`. The original catalog executable was independently read and CRC-checked; the structural/unique patch-location path passed on a copy. This validates installer preparation, not gameplay on every Mac.

## Client behavior (2.1.2 and newer)

- Fetch the small registry in the background when refreshing the IPA catalog and before preparing an installation.
- Verify its Ed25519 signature using either already trusted installer update key. The signature is pinned to `signatures/<revision>.sig` so publishing a new revision cannot mix signatures with an older manifest.
- Enforce exact version/hash pairs and bounded schema/entry counts. Keep a verified bundled seed and re-verified cache for offline use. Never accept an unsigned hash merely because it appears in the download catalog.
- Retain the current verified list on network/signature failures; reject older or changed-content reused revisions within the running client. Structural checks and the separate experimental opt-in remain unchanged.
- This list contains data only: no patch bytes, download URLs, commands or executable code.

An installer upgrade to 2.1.2 is required once. Existing 2.1.1 clients do not fetch this list.

## Maintaining the list

First independently verify and test preparation of the new original executable on a copy. Then run:

```sh
python3 Tools/UpdateTestedIPAs.py --version GAME_VERSION --executable /path/to/original/executable --key /path/outside/repo/update-private.key
```

Review the exact version/hash pair and commit `registry.json` and its **new immutable signature file together**. Never overwrite an old revision's signature. Push the data change to `main`; clients fetch it without another installer release. Do not bump the installer version for a registry-data-only change. Signing private keys remain outside this repository.

To revoke an identity, remove it from a new registry revision and sign that complete registry; clients use the signed list as a replacement, not a union with all historical entries. Offline clients retain their last verified list until they can refresh.
