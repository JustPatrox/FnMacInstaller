<p align="center"><img src="Assets/fnmaclogo.png" width="120" alt="FnMacInstaller logo"></p>
<h1 align="center">FnMacInstaller</h1>
<p align="center">Easy Fortnite Mac installer for FnMacAssistant without Apple ID or any other programs</p>

## Download

Get the **DMG** from [Releases](https://github.com/JustPatrox/FnMacInstaller/releases/latest). Drag **FnMacInstaller.app → Applications**, then open it.

Supply a tested **Fortnite 44.00 KBM IPA**, either the original or **Fortnite-44.00_KBM_fixed.ipa**. Both executable identities are checked by exact SHA-256; unknown/reprepared builds are rejected rather than patched at guessed offsets. Default destination: **`/Applications/Fortnite.app`**. If a FnMacInstaller installation already exists there, the installer asks **Replace / Cancel** instead of making a numbered copy. Quit that installation first. Changed destinations and unrelated applications are rejected.

### Corrected 44.00 IPA

Version 1.5.3 accepts the supplied corrected IPA without removing the executable-hash or expected-byte checks. It packages the components already included in that IPA; it does not implement or modify an upstream instruction-fingerprint fix. Local extraction, compatibility preparation and signature verification are tested, not a successful online match.

To use game-side changes from the corrected IPA, update the installer and install that IPA. The compatibility auto-updater intentionally preserves the embedded game and cannot deliver changes to its executable or bundled third-party libraries. No IPA or game library is distributed in our GitHub release.

## Features

- English drag-and-drop interface, selectable output folder, **Open / Open Folder / Done**.
- One self-contained **Fortnite.app**; launch it normally, without a separate PlayFn app.
- **Fortnite** name in the Dock and application menu.
- Unlocked window proportions, including square and tall windows; renderer refresh after resizing. Minimum content size: 480×320.
- Memory-query compatibility, playback audio, and sandbox UDP-binding permission.
- Declines automatic Apple App Store receipt refresh with a normal StoreKit error; no fabricated receipt or purchase. Apple IAP is unavailable in the local build.
- Local session-storage compatibility for ad-hoc Catalyst: failed generic-password writes use the encrypted macOS keychain, so successful sign-in can be remembered across launches.
- Installer logo in Finder, its live Dock tile, and beside the window title—not on the IPA document.
- **Signed GitHub updates** for the installer and compatibility components.

## Updates

The installer checks the latest stable GitHub release in the background. **Check for Updates…** forces a check; **Update Now** downloads, verifies, installs and relaunches the installer.

Fortnite's startup component checks for compatibility fixes at most once every six hours, before starting the game. Valid fixes update only the native startup component, three adapters and their verification key. The original embedded game is preserved. Updates use APFS cloning and an atomic bundle swap with rollback on failure. A failed/offline check does not stop game startup. Close other copies of Fortnite before opening this installation.

The update channel uses an embedded **Ed25519 public key**, a signed manifest, and SHA-256 payload hashes. HTTPS hosts, package identity/build, archive entries and code signatures are checked; older builds are not installed. Checks use public signed Release assets, not the rate-limited REST API. No GitHub login is required by the app. Signing private keys are **not** in this repository or the release assets.

To receive a newly published compatibility fix immediately, quit Fortnite, then run:

```sh
open -n /Applications/Fortnite.app --args --check-updates
```

This uses the existing updater and downloads only the compatibility package, not the IPA or game assets. Ordinary background checks have a six-hour interval. Installations that predate the updater need the newer installer; an existing IPA can be reused.

Updates to the actual game version or changes requiring a new game executable still require a suitable IPA and a new installation. Runtime compatibility fixes do not download the multi-GB game again.

### Remembering Epic sign-in

The ad-hoc Catalyst process can receive `errSecMissingEntitlement` (`-34018`) when saving credentials with the iOS-style keychain. The local-storage adapter, bundled inside `FnMacMemoryCompat.dylib` to keep existing update clients compatible, routes only failed, exact generic-password requests to the user's native encrypted macOS keychain. String and NSData account/service identifiers are normalized for matching, including explicit local-only flags; their contents are never logged. It does not export credentials, save plaintext token files, modify Epic's authentication flow or grant keychain access groups. Unsupported/protected/synchronizable requests remain with the original API.

You may need to sign in once after installing this fix: a failed earlier write cannot be recovered. Explicit logout still deletes the locally stored entry. A locked/unavailable keychain or expired/revoked Epic session can still require sign-in. Compatibility updates keep the embedded game's existing signature and container unchanged; a complete reinstall or different IPA is not guaranteed to preserve keychain authorization. This is a macOS file-based keychain adapter, not an implementation of all iOS data-protection classes or iCloud Keychain.

### Apple account prompt

The original iOS code may start `SKReceiptRefreshRequest` automatically. That API requests App Store authentication. In this locally signed build the adapter returns `SKErrorPaymentNotAllowed` to the request delegate instead of starting the refresh, and reports Apple IAP as unavailable. It does not manufacture receipts, transactions or purchased access. Other product metadata requests are left unchanged. Epic sign-in and its server-side purchase entitlements are not replaced by this adapter.

## Requirements and status

- Apple Silicon. Tested locally on an **M4 / macOS 27**; other hardware/OS versions are not verified.
- One of the two exact decrypted Fortnite 44.00 KBM executables in `Sources/SupportedBuilds.swift` (original or corrected IPA).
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

`Tests/run-tests.sh` exercises signature/hash rejection, install/update transactions, injected rollback failures, preservation of the embedded game, concurrent-update locking, the Dock image, free-resize fixtures and synthetic session storage across separate sandboxed Catalyst processes, plus mocked StoreKit receipt failure/cancellation and unaffected product requests. Session tests use only generated test values in the local macOS keychain and remove those test entries afterwards. No Epic account or network access is needed by the unit tests.

## Publish a fix

Keep the existing signing private key backed up outside the repository. Losing it prevents already-installed clients from trusting a replacement update channel automatically.

```sh
python3 Tools/SetVersion.py 1.5.5 23  # example: next version and monotonically increasing build
# Edit the source, then commit the version/source changes.
./Tools/Publish.sh /absolute/path/to/update-private.key
```

The publisher builds/tests the app, creates the installer ZIP and compatibility ZIP, signs `update-manifest.json`, verifies the signature against the embedded public key, creates a DMG, uploads a draft release and only then makes it the latest stable release. It never uploads the private key. Do not reuse a published version/tag; increment the build for each fix.

## References and assets

Session storage follows [Apple's Mac keychain implementation notes](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains). [Receipt refresh can present App Store authentication](https://developer.apple.com/documentation/storekit/skreceiptrefreshrequest); the adapter reports a failure, not a successful or validated receipt.


Update verification uses [Apple CryptoKit](https://developer.apple.com/documentation/cryptokit/curve25519/signing/publickey/isvalidsignature(_:for:)) and the [GitHub release downloads](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases). Window sizing follows [AppKit's resize-increment/aspect-ratio behavior](https://developer.apple.com/documentation/appkit/nswindow/aspectratio).

Fortnite/Epic names and the game icon belong to their respective owners. The FnMac logo was supplied for this project. This project is not affiliated with Epic Games or Apple. No license to third-party game code/assets is granted here.

## Startup loading and replacement (1.5.4)

New installations load the three local compatibility adapters through ordinary executable dependencies rather than `DYLD_INSERT_LIBRARIES`. This preserves the executable at dyld image index zero, avoiding the corrected IPA's observed initialization crash when its library reads executable-relative data from image zero. Only validated zero-filled Mach-O header padding is used; executable section bytes and third-party library implementations are not changed by the linkage step. Relative paths keep the application relocatable.

Legacy installations without the affected library retain environment-based adapter loading. An older corrected-IPA installation requires one reinstall with 1.5.4: compatibility updates deliberately do not rewrite the embedded executable. Opening the embedded application directly also loads the linked adapters in new installations.

Replacement prepares and signs the complete new app before touching the existing one. The previous app is moved to a private, hidden `.noindex` transaction backup and restored if installation or verification fails. After success, that temporary previous app is removed. Download containers, preferences and keychain items are not deleted; a changed game signature or expired credentials can still require sign-in. Other copies such as `Fortnite (2).app` are not automatically deleted. CLI confirmation is `--patch IPA OUTPUT --replace`.
