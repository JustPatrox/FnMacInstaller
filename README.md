<p align="center"><img src="Assets/fnmaclogo.png" width="120" alt="FnMacInstaller logo"></p>
<h1 align="center">FnMacInstaller</h1>
<p align="center">Easy Fortnite Mac installer for FnMacAssistant without Apple ID or any other programs</p>

## Download

Get the **DMG** from [Releases](https://github.com/JustPatrox/FnMacInstaller/releases/latest). Drag **FnMacInstaller.app → Applications**, then open it.

Supply your original **Fortnite 44.00 KBM IPA**. The tested executable is checked by SHA-256; other/repatched builds are rejected rather than patched at guessed offsets. Default destination: **`/Applications/Fortnite.app`**. Existing applications are never overwritten; collisions get a numbered name.

## Features

- English drag-and-drop interface, selectable output folder, **Open / Open Folder / Done**.
- One self-contained **Fortnite.app**; launch it normally, without a separate PlayFn app.
- **Fortnite** name in the Dock and application menu.
- Unlocked window proportions, including square and tall windows; renderer refresh after resizing. Minimum content size: 480×320.
- Memory-query compatibility, playback audio, and sandbox UDP-binding permission.
- Installer logo in Finder, its live Dock tile, and beside the window title—not on the IPA document.
- **Signed GitHub updates** for the installer and compatibility components.

## Updates

The installer checks the latest stable GitHub release in the background. **Check for Updates…** forces a check; **Update Now** downloads, verifies, installs and relaunches the installer.

Fortnite's startup component checks for compatibility fixes at most once every six hours, before starting the game. Valid fixes update only the native startup component, three adapters and their verification key. The original embedded game is preserved. Updates use APFS cloning and an atomic bundle swap with rollback on failure. A failed/offline check does not stop game startup. Close other copies of Fortnite before opening this installation.

The update channel uses an embedded **Ed25519 public key**, a signed manifest, and SHA-256 payload hashes. HTTPS hosts, package identity/build, archive entries and code signatures are checked; older builds are not installed. Checks use public signed Release assets, not the rate-limited REST API. No GitHub login is required by the app. Signing private keys are **not** in this repository or the release assets.

Updates to the actual game version or changes requiring a new game executable still require a suitable IPA and a new installation. Runtime compatibility fixes do not download the multi-GB game again.

## Requirements and status

- Apple Silicon. Tested locally on an **M4 / macOS 27**; other hardware/OS versions are not verified.
- The exact decrypted Fortnite 44.00 KBM build accepted by the installer.
- APFS destination for automatic compatibility updates.
- Local ad-hoc signing uses **no Apple ID, Sideloadly or PlumeImpactor**. This remains a **sideloaded installation**, not an unsigned app or an official native Mac build.
- No global macOS protections are disabled. The audio fix is playback-only; microphone/voice chat are not enabled. A new installation may ask for Epic sign-in.

The deployment target in the build metadata is not a promise that every older macOS release can run the game. Game binaries, IPAs, account data and caches are not distributed by this repository.

## Build and test

Requires Xcode command-line tools on macOS:

```sh
./BUILD.sh
./Tests/run-tests.sh
./BUILD_DMG.sh "$PWD/FnMacInstaller-custom.dmg"
```

`Tests/run-tests.sh` exercises signature/hash rejection, install/update transactions, injected rollback failures, preservation of the embedded game, concurrent-update locking, the Dock image and free-resize fixtures. Network requests are not needed by the unit tests.

## Publish a fix

Keep the existing signing private key backed up outside the repository. Losing it prevents already-installed clients from trusting a replacement update channel automatically.

```sh
python3 Tools/SetVersion.py 1.5.1 16  # version and monotonically increasing build
# Edit the source, then commit the version/source changes.
./Tools/Publish.sh /absolute/path/to/update-private.key
```

The publisher builds/tests the app, creates the installer ZIP and compatibility ZIP, signs `update-manifest.json`, verifies the signature against the embedded public key, creates a DMG, uploads a draft release and only then makes it the latest stable release. It never uploads the private key. Do not reuse a published version/tag; increment the build for each fix.

## References and assets

Update verification uses [Apple CryptoKit](https://developer.apple.com/documentation/cryptokit/curve25519/signing/publickey/isvalidsignature(_:for:)) and the [GitHub release downloads](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases). Window sizing follows [AppKit's resize-increment/aspect-ratio behavior](https://developer.apple.com/documentation/appkit/nswindow/aspectratio).

Fortnite/Epic names and the game icon belong to their respective owners. The FnMac logo was supplied for this project. This project is not affiliated with Epic Games or Apple. No license to third-party game code/assets is granted here.
