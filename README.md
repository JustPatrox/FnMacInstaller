<p align="center"><img src="Assets/fnmaclogo.png" width="120" alt="FnMacInstaller logo"></p>
<h1 align="center">FnMacInstaller</h1>
<p align="center">Easy Fortnite Mac installer for FnMacAssistant without Apple ID or any other programs</p>

## Unreleased

<!-- working-version -->
Working version: **2.2.2**, internal build **59**.
<!-- /working-version -->

The working version is retained across pending edits. After publication, the next
requested change starts the next patch version and internal build.

- The base compatibility library is now verified against a SHA-256 built into the installer instead of the `.sha256` file published next to it, so replacing the release files can no longer pass verification. Changing `BypassDownload.version` also requires updating `BypassDownload.sha256` with the value printed by `Tools/SyncBypass.sh`.

## 2.2.1

Version **2.2.1**, internal build **58**.

- Fixed installation failures caused by Finder information or resource forks during app signing. The installer removes these two attributes from staged copies only, preserving the source IPA and quarantine metadata.

## 2.2.0

Version **2.2.0**, internal build **57**.

- New installations and Repair installed Fortnite use V44.14.0 in place of V44.12.0 and remove unreferenced V44.12.0 duplicates.

- A persistent Update Runtime banner compares your selected managed Fortnite installation with the bundled runtime on startup and when returning to the installer. Quit Fortnite and click the banner to update offline without changing your profile or reinstalling the IPA.

- The render view now uses two Metal drawables instead of three to reduce stalls with the graphics panel open. This leaves VSync and the selected FPS limit unchanged.
- Low Input Latency now defaults to on for FnMac Graphics (KBM) when no preference has been saved. You can switch it off in Graphics → Input. Saved preferences, VSync and FPS limits are unchanged.

## 2.1.9

Version **2.1.9**, internal build **56**.

- The installer now downloads FnMacBypass V44.12.0 (automatic replay recording gate) for new installations and **Repair installed Fortnite**, from the fixed release URL with SHA-256 verification.

## 2.1.8

Version **2.1.8**, internal build **55**.

- Stale base libraries referenced only by weak load commands are now removed, because the system skips missing weak dylibs. Strong references still stop the cleanup without changes.

## 2.1.7

Version **2.1.7**, internal build **54**.

- Fixed a 2.1.6 installation and repair failure: a possible library reference now skips optional cleanup instead of canceling the operation. The installer preserves the potentially needed files.

## 2.1.6

Version **2.1.6**, internal build **53**.

- Installation and repair clean up redundant 44.10.2 and 44.11.2 library files in staged Frameworks, preserving the linked filename.

## 2.1.5

Version **2.1.5**, internal build **52**.

- Uses FnMacBypass V44.11.2 for new installations and **Repair installed Fortnite**, from the fixed upstream release URL with SHA-256 verification. The published dylib matches the supplied FnMac-V44.11.2.dylib byte for byte. The existing linked filename is preserved for installed-game compatibility.

## 2.1.4

Version **2.1.4**, internal build **51**.

- Discord Rich Presence now shows **Playing Festival** with the current song, artist, cover and elapsed song time on Main Stage. Previews and lobby music are ignored.

- Defaults Festival Main Stage Mobile Gameplay Orientation to **Landscape** when the first native client-settings download finishes at startup. The game’s HTTP delegate receives only the adjusted Festival enum in that compressed profile; VSync, graphics, bindings and other partitions stay unchanged. Later in-session choices are not forced and no installer checkbox is added. Network requests, transport responses, headers, errors and non-settings bodies retain their normal handling.
- Preserves the Metal drawable aspect ratio, including portrait content, instead of stretching it to the Mac window. Letterboxing/pillarboxing uses a black background; game render dimensions and graphics preferences are not overwritten. Touch/click coordinates are transformed into that content area, and black bars do not deliver game clicks.
- Preserves native window sizing without a fixed launch resolution. Fullscreen transitions and transparent or high-level KBM windows are left alone.
- Opens in a window. The first Catalyst scene starts with fullscreen unavailable until the first local click, key press or menu interaction. The legacy fullscreen flag is ignored, with no timer or automatic mode change. Reopening a running game leaves its window alone.
- Declares microphone usage on the responsible outer Fortnite launcher to prevent the Festival TCC termination seen when joining voice chat. macOS still controls consent; this does not grant microphone access. New installations, profile-runtime refreshes and updates applied by this installer add the declaration.
- An old launcher applying a runtime update with old updater code cannot migrate new outer Info.plist keys. For existing installations use this installer’s **Compatibility profile → Apply** once, even after an automatic runtime update; the metadata repair is detected at the same build.

- Adds **Replace** immediately left of **Back** when a recognized external Fortnite installation occupies the destination. The message now says **Replace it or choose another output folder**.
- Replacement requires the button's explicit approval, prepares and verifies a new app before swapping, leaves game-data folders untouched and removes the previous app after success by default. **Installation → Keep previous app when replacing** optionally retains it under a `.noindex` backup; the setting defaults off. A failed swap restores the previous app. Unrelated folders, links and stale approvals remain rejected.

## 2.1.3

Version **2.1.3**, internal build **50**.

- Adds **Settings → Installer updates → Check Runtime Updates…** directly beside **Check for Updates…**. It checks the Fortnite selected in Compatibility profile against the latest signed public release immediately, independently of the installer check.
- A runtime check can run while the game is open. Installing requires an explicit confirmation and a closed game; the installer never closes it automatically. The update is prepared and verified on a clone, replaces only the runtime components transactionally and keeps the previous app as a backup. IPA files, game downloads, current graphics choices and sessions are preserved.
- Automatic installer and startup-runtime update checks are eligible every **two hours**, rather than six. Manual checks bypass the interval. A failed or unverified manifest check no longer advances the last-successful-check timestamp.
- An existing Fortnite receives the shorter interval when its runtime is updated to 2.1.3; updating only the installer does not change the code already installed in the game.

## 2.1.2

Version **2.1.2**, internal build **49**.

- Tested IPA identities are now fetched from the repository's signed `TestedIPAs/registry.json`, with an immutable signature URL for each revision. Both installer update keys are accepted. Refresh runs off the UI thread on catalog refresh and before installation; it never downloads or runs game code.
- A verified bundled seed and a re-verified last-good cache provide offline fallback. Exact game-version/SHA-256 pairs remain mandatory unless the user opts into experimental installation. Invalid, tampered, oversized, older or reused revisions do not broaden acceptance. Structural checks and the unique memory-constant search remain in place.
- The updated catalog KBM 44.00.1 executable (`41587351ec7fe91b5fb3233044e7b071667d49b4c1453fd3b2c705f7009cccbd`) was checked against the catalog archive CRC, app identity and version, and the existing structural/unique-location preparation path on a copy. This is installer-preparation validation, not a claim of gameplay testing on every Mac.
- After installing this version once, new tested hashes can be delivered by a signed registry-only repository change without changing the installer version or publishing an installer release. See [Tested IPAs](TestedIPAs/README.md).
- Adds **Keep running when switching apps in fullscreen**, enabled by default. The frame adapter balances game-delegate app/scene focus-loss callbacks without spoofing AppKit focus or capturing background input. Hiding, minimizing, user-session deactivation and system sleep retain their normal paths; the background activity allows idle system sleep. Synthetic lifecycle tests pass; a live fullscreen game-switch test is still required before treating this as a confirmed gameplay fix.
- Removes the installer VSync/frame-pacing checkbox and automatic startup INI changes. Legacy enabled preferences and launcher flags no longer force VSync or a lobby FPS cap. Change these settings inside Fortnite; the installer does not undo your current in-game choice.
- No running game is restarted or modified automatically by this installer release.

## 2.1.1

Version **2.1.1**, internal build **48**.

- Corrects the 2.1.0 merge: the base compatibility library download from AlexGRDev's fixed HTTPS URL is active again during IPA installation, with SHA-256, size and ARM64 dylib validation before it is placed in the staged app and locally signed. A failed download, checksum or validation stops the installation; there is no silent fallback to an older bundled copy.
- The managed base library replaces `Frameworks/FnMacBypass-V44.10.1.dylib`, as in the upstream installer. User-selected Advanced dylibs remain separate in `Frameworks/FnMacOptional/`; they are never selected or downloaded automatically.
- This restores the fixed-URL flow from `fa6eec5`; a signed `latest.json` bypass manifest is not implemented. Existing installer update signatures and both trusted keys are unchanged.
- **Settings → Repair installed Fortnite** is always visible and open immediately below Compatibility profile, above the general options, without an extra tab or disclosure. It updates the base library in an existing managed Fortnite.app without an IPA or asset redownload. It requires the game to be closed, prepares an APFS clone, preserves signing entitlements, signs/verifies the changed library and both app layers, then replaces atomically while retaining the previous application in a hidden `.noindex` backup. It does not change game settings, data containers, optional libraries or session storage. macOS may request keychain authorization after signing.
- The repair and install paths use the same verified base download. A component-only auto-update still does not replace the embedded game's base library. No repair is run automatically; select Repair Base Library with Fortnite closed to apply it to an existing installation.

## 2.1.0

Version **2.1.0**, internal build **47**.

- Integrates AlexGRDev's `v2.0.9` source tag (`aeae0fc`), already contained in the current merge base, while preserving the local Glass Tabs interface and signed auto-update support.
- Preserves the newer upstream direct-URL/checksum metadata helpers while keeping optional dylibs user-selected only; installing does not fetch a predefined dylib.
- Advanced, Compatibility profile, Diagnostics and Installer updates share a native disclosure header with a full-width click area, minimum 32-point row height before UI scaling, keyboard activation and accessible state. The rule is recorded in AGENTS.md for future sections.
- Use my IPA → **Advanced** is a collapsible section, closed by default, containing optional dylibs: select your own local ARM64 files with **Add dylibs…**, review the list and remove individual entries before pressing **Install IPA**. The IPA chooser remains visible above it; opening or closing Advanced preserves both selections. There is no predefined dylib catalog or automatic dylib download. An empty selection preserves the libraries already in the IPA; catalog installs do not inherit this selection.
- Selected dylibs are copied into `Frameworks/FnMacOptional/`. Dependencies are appended to the executable without changing existing ordinals, then retargeted libraries and the staged bundle are locally signed and verified before committing the installation. Original local files are unchanged.
- The optional list accepts up to eight libraries, 64 MiB per file and 128 MiB total. Links, malformed or unsupported Mach-O files and duplicate filenames are rejected. Selected bytes are snapshotted before installation; remove an entry with its × button. External libraries must be compatible with the IPA and include any non-system dependencies they need.
- The enlarged Glass Tabs interface uses real font, control and layout metrics rather than magnifying a rendered view, keeping native text sharp. Update Assets remains excluded, and signed auto-update and compatibility profiles remain available.

## 2.0.9

Version **2.0.9**, internal build **46**.

- Window: the title bar and its traffic-light buttons stay visible by default. The KBM tweak no longer forces borderless mode at launch. Set `FNMAC_SHOW_TITLEBAR` or the `ShowFortniteTitleBar` option to change it.
- The bypass is built in the private AlexGRDev/FnMacNativePort repository. `Tools/SyncBypass.sh` (needs an authenticated `gh` with write access to AlexGRDev/FnMacInstaller) takes its latest release, verifies the dylib against its `.sha256` and publishes both as the `bypass-VX.Y.Z` release of AlexGRDev/FnMacInstaller, without marking it as the latest release. `--dry-run` only downloads and verifies; `--source-tag TAG` picks another source release.
- The bypass currently published in FnMacNativePort (V44.10.2) has not been verified in game.
- Updates: the signed update manifest is accepted if it validates with either embedded Ed25519 key, JustPatrox's `UpdatePublicKey.bin` or AlexGRDev's `UpdatePublicKey-macbook.bin`. Any other signature is rejected and nothing is installed.

## 2.0.8

Version **2.0.8**, internal build **45**.

- Temporarily removes Update Assets from the installer until it is ready. The tab, preview entry point and running service are excluded from the shipping app.
- Install Fortnite, Use my IPA, Settings, compatibility profiles and signed auto-updates remain available. Existing game downloads and data are untouched.

## 2.0.7

Version **2.0.7**, internal build **44**.

- Includes the merged game-entitlements/signing changes from PR #3 by AlexGRDev: the launcher template, installed outer app and game signing now use consistent sandbox/network/library-validation entitlements.
- Adds local-network usage text, controller support metadata and the games category to the Fortnite launcher template.

## 2.0.6

Version **2.0.6**, internal build **43**.

- Update Assets can detect managed game-data folders from its public display log when container metadata is unavailable, offers a chooser for ambiguous folders, and remembers an explicitly selected folder.

- Update Assets follows startup log rotation/truncation and clears old requests/configuration instead of stopping. The installation/data-folder disclosure is now a full-width 40-point button.

Historical FnMacInstaller display-log formats are recognized, so users do not need to identify UUIDs. Genuine ambiguity uses human-readable labels. Reader regression tests cover file replacement, truncation, disappearance/recreation, and partial-line recovery; the folder control was also opened/closed in the live native UI.

This release fixes detection and startup-log handling. A complete real Epic resource-update flow and the reported gameplay stutter resolution remain pending confirmation.

## 2.0.5

Version **2.0.5**, internal build **42**.

- Discover the active named com.epicgames.FortniteGame container as well as UUID containers, without reading protected metadata. Manual Apply Profile also checks session libraries in same-build previews.
- Limit the session bridge connection grace period to process startup. Later calls fail promptly if its private listener is absent, and can recover as soon as it returns. Existing credential and peer authorization checks are unchanged.

- Add Update Assets for requested game-resource downloads: named/UUID container detection, explicit data-folder selection, ChunkDb and Direct Install parsing, pause/cancel, closed-game batch application with recovery, and engine verification after reopening. This does not treat ESP-CON-000 as a universal download error. Implementation based on FnMacAssistant's Update Assistant; credit/license included.

The resource-download pipeline was tested with local fixtures and a mocked CDN; an actual Epic resource update has not yet been verified. The named-container and missing-listener fixes have regression coverage, but resolution of reported gameplay stutter on affected Macs remains unconfirmed.

## 2.0.4

Version **2.0.4**, internal build **41**.

- Keep a smaller landscape game window at its current size on startup instead of enlarging it automatically. Portrait and oversized windows still use the usual initial fit.
- Discord Rich Presence now skips unrelated log messages before decoding them, reducing launcher CPU work during bursts of asset-loading messages.

- Manual Apply Profile can refresh the window component from an earlier same-build preview without downloading the IPA again.

These changes reduce measured overhead. Resolution of reported gameplay stutter on affected Macs remains unconfirmed.

## 2.0.3

Version **2.0.3**, internal build **40**.

Performance:  coalesce external title-bar/control changes once per main run-loop turn and ignore unchanged KVO values. Explicit option changes remain synchronous. A synthetic 500-burst fixture reduces full policy applications from 3,500 to one; this measures eliminated UI work, not an in-game FPS guarantee. Temporary 1.6.1–1.6.4 profiles now refresh the drawable on window events rather than unconditionally on every one-second chrome poll. Actual resize/backing changes still trigger a refresh.

Gameplay improvement on the affected Macs is still awaiting user confirmation; the regression tests verify eliminated redundant UI/drawable work, not a guaranteed FPS improvement.

### Glass Tabs

**Install Fortnite**, **Use my IPA** and **Settings** use the selected Glass Tabs layout. Choosing or dropping a local file stages it; **Install IPA** starts installation. **Download & Install** uses a dedicated transfer screen with measured progress, pause/resume and cancel. **Settings → Installer updates** retains manual and automatic update checks.

## 2.0.2

Version **2.0.2**, internal build **39**, includes:

- Tested Fortnite **44.00.1 Regular, Tweaked and KBM** installation support and a Latest Version label that preserves hotfix components.
- Signed compatibility updates declare the game versions they support, including 44.00.1. **Apply Profile** can refresh older bundled runtime components while retaining the installed game and downloads.
- **Allow untested Fortnite IPAs (experimental)** in Settings → Installation, off by default, for attempting compatible newer builds before a tested-hash update.
- Optional **Launch & Record**, **Mark Stutter / Control–Option–L**, **Stop & Save** and **Show Report** diagnostics with bounded local CPU/memory/disk/system metrics and categorized stack samples.
- A correctly sized, proportional IPA drop-area icon.
- A version-cycle helper that keeps a pending version across edits and starts the next patch version only after publication.

### Experimental IPA installation

Settings → **Installation → Allow untested Fortnite IPAs (experimental)** is off
by default. Turn it on to try a newer/unrecognized Fortnite IPA before its exact
version/executable hash has been added to the installer. The choice applies to
the next installation and is independent of compatibility profiles and RPC.

This bypasses only the tested-build list. The installer still requires the
Fortnite bundle identity, numeric version, a generic ARM64 iOS executable, valid
load commands, no active encryption and a unique expected UTF-16 memory constant
inside a read-only `__TEXT/__ustring` section. Missing or ambiguous patch content,
changed executable data and incompatible layouts stop installation before the
existing application is replaced. Already prepared apps are not accepted as raw
experimental inputs. Extraction, adapter-linking checks, local signing and final
signature verification remain in force.

Untested installations are explicitly labelled **EXPERIMENTAL** in the saved
preparation report and completion dialog, not described as tested builds. New game
versions can still require patcher changes if their layout or runtime changes;
enabling this option is an attempt, not a compatibility guarantee. Reset to
Defaults turns it off again. CLI opt-in is explicit per operation:
`--verify-ipa IPA --allow-untested` or
`--patch IPA OUTPUT [--replace] --allow-untested`.

### Fortnite 44.00.1 support

The installer validates executable SHA-256 **together with the declared game
version**. The original tested 44.00 identities remain accepted; new 44.00.1
Regular, Tweaked and KBM identities are added only after local inspection and
preparation/signature tests. With experimental mode off, unknown or altered
executables remain rejected before replacement. Experimental checks also reject
already prepared inputs. The memory-configuration constant is still
located uniquely by content, rather than a fixed byte offset. The catalog's
Latest Version label now preserves hotfix components such as `44.00.1`.

If a 44.00.1 installation was created by an older installer/bootstrap, update the
installer, close Fortnite and use **Settings → Compatibility Profile → Apply
Profile** once to refresh the local runtime without downloading the IPA again.
This also repairs older runtime code that only accepted 44.00 compatibility
updates. Signed update payloads enumerate supported game versions; an undeclared
game version is left unchanged rather than receiving unvalidated components.

### Optional lag diagnostics

Settings → **Diagnostics → Launch & Record** opens the selected installed Fortnite,
or attaches to it if it is already running. The installer records native CPU,
physical memory, page-ins, disk-I/O deltas, system CPU, memory pressure,
compression/swap counters and thermal state every two seconds. It changes no
game settings and starts no diagnostics during normal play.

Use **Control–Option–L** in Fortnite (or **Mark Stutter** in the installer) when a pause occurs. The shortcut exists only during recording; a shortcut conflict is recorded and the button still works. It timestamps the incident and requests
a one-second, 10 ms stack sample (rate-limited to once per 15 seconds). Only
GPU/presentation, shader, asset-I/O, video, synchronization, keychain and network
category counts survive; raw stack text is discarded. This optional sample adds
some overhead, and switching to the installer can background the game.

**Stop & Save** ends recording without closing Fortnite. **Show Report** opens
the private local report folder under `~/Library/Logs/FnMacInstaller/Diagnostics`.
Keep the installer open during the test; capture stops when the game exits, at
20 minutes, or at its 2 MiB timeline limit. Reports contain no raw game logs,
account data, process arguments or automatic upload. Add a `NOTE.txt` describing
the mode, approximate stutter time, VSync, resolution and FPS limit before sharing.
The timeline and categorized stacks provide evidence, not an automatic root-cause
verdict or a substitute for GPU/frame-time profiling.

## 2.0.1

- The download bar now fills proportionally to received/total bytes and matches the percentage label. Pause/resume preserve its fill. Connections, unknown-size transfers and installation stages use a separate activity spinner rather than a bouncing bar or an invented percentage.
- Added **1.6.1 (Temporary)**, **1.6.2 (Temporary)** and **1.6.3 (Temporary)** window-method profiles. There are seven profile choices in total. Version-tag comparisons confirm that 1.6.1/1.6.2 share window code, as do 1.6.3/1.6.4; the selector states this explicitly. These are not full historical runtime downgrades. Current session/audio/input/RPC components remain common.
- Profile schema 3 enables the native-title-area choices through a component-only update while Fortnite is closed. Original game downloads and the session vault are preserved.

Public version: **2.0.1**, internal build **38**. Signed stable auto-update uses the existing pinned key.

## 2.0.0

This release introduces the redesigned **Install Fortnite / Use your IPA / Settings** interface, direct catalog downloads with progress and pause/cancel controls, support for the tested Regular/Tweaked/KBM variants, and compatibility profiles including **1.6.4 (Temporary)**. Updates use the existing pinned signing key. The public version is **2.0.0**, internal build **37**.

Profiles select current-runtime feature sets inspired by earlier versions, not exact historical binaries. Game downloads and the session vault are preserved by compatibility updates. Profile-enabled components may need a one-time activation from Settings with Fortnite closed. Recommended remains the default; this release does not claim a universal stutter fix.

## Download

Get the **DMG** from [Releases](https://github.com/JustPatrox/FnMacInstaller/releases/latest). Drag **FnMacInstaller.app → Applications**, then open it.

Use **Install Fortnite** to select an IPA from the live FnMacAssistant catalog, read its description, then download and install it in one step. **Use your IPA** accepts an existing local file or drag-and-drop. Tested 44.00 and 44.00.1 Regular, Tweaked and KBM executables are checked by exact version/SHA-256. Unknown builds are rejected by default; optional experimental installation retains structural checks. Already prepared apps are not raw IPA inputs. The unique memory-configuration constant is located by content, not a fixed offset. Default destination: **`/Applications/Fortnite.app`**. If a FnMacInstaller installation already exists there, the installer asks **Replace / Cancel** instead of making a numbered copy. Quit that installation first. Changed destinations and unrelated applications are rejected.

### Corrected 44.00 IPA

Version 1.5.3 accepts the supplied corrected IPA without removing the executable-hash or expected-byte checks. It packages the components already included in that IPA; it does not implement or modify an upstream instruction-fingerprint fix. Local extraction, compatibility preparation and signature verification are tested, not a successful online match.

To use game-side changes from the corrected IPA, update the installer and install that IPA. The compatibility auto-updater intentionally preserves the embedded game and cannot deliver changes to its executable or bundled third-party libraries. No IPA or game library is distributed in our GitHub release.

## Features

- English sidebar navigation: **Install Fortnite**, **Use your IPA**, **Settings**. Selectable output folder and **Open / Open Folder / Done**.
- Streaming HTTPS IPA download with byte/percentage progress, **Pause / Resume / Cancel**, bounded size and a private temporary folder. Temporary downloads are removed after success, failure or cancellation; user-selected source IPAs are never removed. Unknown download sizes show indeterminate progress.
- Navigation and button design adapted from [FnMacAssistant](https://github.com/isacucho/FnMacAssistant); see `THIRD_PARTY_NOTICES/FnMacAssistant.txt`. No game IPA is bundled with the installer.
- One self-contained **Fortnite.app**; launch it normally, without a separate PlayFn app.
- **Fortnite** name in the Dock and application menu.
- Unlocked window proportions, including square and tall windows; renderer refresh after resizing. Minimum content size: 480×320.
- Memory-query compatibility, playback audio, and sandbox UDP-binding permission.
- Declines automatic Apple App Store receipt refresh with a normal StoreKit error; no fabricated receipt or purchase. Apple IAP is unavailable in the local build.
- Local session-storage compatibility for ad-hoc Catalyst: failed generic-password writes use the encrypted macOS keychain, so successful sign-in can be remembered across launches.
- Installer logo in Finder, its live Dock tile, and beside the window title—not on the IPA document.
- **Signed GitHub updates** for the installer and compatibility components.

## Updates

**Settings → Updates** shows the current installer version/build, automatic-check and automatic-download preferences, **Check for Updates…**, and **Open Releases**. Both automatic options default to on. Automatic downloads only stage a signature/hash-verified installer payload in memory; **Update Now** is still required before applying it. Turning off automatic checks does not prevent a manual check. Only the signed stable release endpoint is used; there is no channel selector.

These preferences control the installer, not the game's separate compatibility updater described below. An older installer version alone does not prove which compatibility build is currently installed in Fortnite.app.

Fortnite's startup component checks for compatibility fixes at most once every two hours, before starting the game. Valid fixes update only the native startup component, three adapters and their verification key. The original embedded game is preserved. Updates use APFS cloning and an atomic bundle swap with rollback on failure. A failed/offline check does not stop game startup. Close other copies of Fortnite before opening this installation.

The update channel uses an embedded **Ed25519 public key**, a signed manifest, and SHA-256 payload hashes. HTTPS hosts, package identity/build, archive entries and code signatures are checked; older builds are not installed. Checks use public signed Release assets, not the rate-limited REST API. No GitHub login is required by the app. Signing private keys are **not** in this repository or the release assets.

To receive a newly published compatibility fix immediately, quit Fortnite, then run:

```sh
open -n /Applications/Fortnite.app --args --check-updates
```

This uses the existing updater and downloads only the compatibility package, not the IPA or game assets. Ordinary background checks have a six-hour interval. Installations that predate the updater need the newer installer; an existing IPA can be reused.

Updates to the actual game version or changes requiring a new game executable still require a suitable IPA and a new installation. Runtime compatibility fixes do not download the multi-GB game again.

### Original-style presence details

Presence now uses the original registered `freepass` / `battlepass` small-image assets, including a tooltip. The main image keeps the purple F chosen for this project. This reproduces supported Discord fields and visual conventions, not Epic's closed-source integration byte for byte.

Current-launch log events identify the selected public experience/playlist and supply queue, match-found and world transitions plus bounded party counts. Names come from public metadata rather than a fixed list of modes. The resolved experience title is displayed on its own; a playlist title is only a fallback, never an appended second mode. In a match, the timer starts at the observed world-start event. Account/member identifiers and join secrets are never published. Join/spectate actions are not advertised without a working, authorized join mechanism.

The shipping logs inspected here do **not** confirm Battle Pass ownership or the live season level. `CachedPlayerLevel=0` and loaded Battle Pass plugin names are not treated as ownership/progress evidence. The small badge is therefore based on explicit user confirmation, never inferred from skins, installed assets or purchases. For example, after confirming the account uses the free pass:

```sh
/Applications/Fortnite.app/Contents/MacOS/Fortnite --discord-pass free
# If the user confirms a purchased pass:
/Applications/Fortnite.app/Contents/MacOS/Fortnite --discord-pass premium
# Clear confirmation and omit the unverified badge:
/Applications/Fortnite.app/Contents/MacOS/Fortnite --discord-pass auto
```

Confirmation is scoped to the embedded game's reported version and expires after 30 days. Change/reset it when switching Epic accounts or buying the pass. No Epic credentials, receipts, purchase APIs or game/server behavior are changed. The formatter supports a level tooltip if a reliable source supplies a level, but the current shipping integration does not invent it or claim live level detection.

### Remembering Epic sign-in

The ad-hoc Catalyst process can receive `errSecMissingEntitlement` (`-34018`) when saving credentials with the iOS-style keychain. The local-storage adapter, bundled inside `FnMacMemoryCompat.dylib` to keep existing update clients compatible, routes only failed, exact generic-password requests to the user's native encrypted macOS keychain. String and NSData account/service identifiers are normalized for matching, including explicit local-only flags; their contents are never logged. It does not export credentials, save plaintext token files, modify Epic's authentication flow or grant keychain access groups. Unsupported/protected/synchronizable requests remain with the original API.

The current adapter forwards these requests to the **native outer launcher**, rather than asking the injected/modified game process to read the macOS keychain itself. A per-launch Unix socket lives inside the existing game container, uses mode 0600, checks the current UID and exact kernel-reported game PID, and is checked against the native host PID by the client. The server accepts only bounded requests for this adapter's fixed service namespace and validates each stored envelope's identity. Updates/deletes use an expected-value check to avoid overwriting concurrent changes. There is no TCP listener, credential file, exported token, permissive ACL, or keychain-unlock command.

The launcher remains alive when RPC is disabled. Version 1.6.3 uses **one native-owned encrypted keychain vault**, `local.fnmacinstaller.fortnite.session.v2`, rather than individually authorized legacy items. The vault holds up to 32 independently hashed identities with validated envelopes (256 KiB each, 8 MiB total). Successfully authorized data is memoized only in native-process memory; cache hits check the keychain's unlocked status and item modification metadata, and lock/change events invalidate it. Writes reload storage and retain expected-value checks. A cancelled/denied authorization is latched for the entire vault until the next launcher session, rather than prompting once per virtual identity.

**Upgrading from v1.6.2 or older requires one Epic sign-in.** Legacy v1 records are left intact and are not read, automatically migrated, deleted or granted broader access by v2. Existing game downloads and the data container remain unchanged; no IPA reinstall or game-data redownload is needed for this compatibility fix. Explicit logout deletes the corresponding v2 identity. A locked keychain, expired/revoked Epic session, or changed ad-hoc native signature can still require normal authentication/authorization. The adapter does not collect the Mac/Apple password or disable macOS keychain controls.

An older running bootstrap must be fully quit/reopened after its first protocol update. Later compatible updates re-execute the newly installed bootstrap before starting the game. Opening the internal app without its native launcher fails closed for fallback session persistence. This is a macOS file-based keychain adapter, not an implementation of all iOS data-protection classes or iCloud Keychain.

### Apple account prompt

The original iOS code may start `SKReceiptRefreshRequest` automatically. That API requests App Store authentication. In this locally signed build the adapter returns `SKErrorPaymentNotAllowed` to the request delegate instead of starting the refresh, and reports Apple IAP as unavailable. It does not manufacture receipts, transactions or purchased access. Other product metadata requests are left unchanged. Epic sign-in and its server-side purchase entitlements are not replaced by this adapter.

## Options and macOS window title bar (1.6.0)

`Settings` is a dedicated sidebar page. All sections stay packed at the top and scroll when needed. The settings descriptors and preference domain are shared with the existing launcher; changing the installer UI does not reset saved choices.

`Show macOS title bar and window buttons` is **on by default**. Disable it for a clean Fortnite window without native red/yellow/green controls or title. Previously saved explicit choices are preserved. It controls only macOS window chrome, not Fortnite's Jugar/Season/Shop navigation. The choice is saved on this Mac and applies on the next game launch; no IPA reinstall is needed. The unsandboxed installer/launcher share a small preferences domain. The launcher passes the selected boolean explicitly and aligns the KBM IPA’s existing borderless setting through a volatile NSArgumentDomain override, before its window constructors run. Saved in-game borderless preferences are not overwritten. Fullscreen remains managed by macOS; resizing and scene delegates are preserved.

The window adapter also restores the standard controls' shared container, which KBM can hide independently of the buttons. Per-window KVO keeps the chosen chrome policy consistent when later borderless writes arrive, rather than waiting for the one-second fallback timer. Only enrolled game windows and their standard chrome views are observed; panels, unrelated windows, game content, and native fullscreen transitions are left alone. Regression tests reproduce a hidden parent and 100 later hide/style writes, verify the off state, and verify suspension/restoration around fullscreen notifications.

When enabled, the native title and window buttons overlay the game itself: the content fills the title area and the native titlebar background is transparent. There is no separate black strip, blur or visual-effect overlay. KBM's volatile borderless-rendering argument stays enabled in both visibility states; the option controls the native title/buttons rather than reserving another content band. The default is on; fullscreen chrome remains controlled by macOS.

This release includes the verified receipt-refresh scope correction and native Discord Rich Presence described below. The unfinished mouse-lock experiment remains opt-in for development (`FNMAC_EXPERIMENTAL_POINTER_LOCK=1`) and is **not** enabled or advertised as fixed for public users.

## Discord Rich Presence

On Festival Main Stage the launcher follows the game's local performance events, rather than using the last song loaded or previewed. It checks the log once per second during Festival and every five seconds elsewhere. Each performance uses its own start time. On the results screen or after leaving Festival, normal game presence returns.

Song metadata comes from [Epic’s public track catalog](https://fortnitecontent-website-prod07.ol.epicgames.com/content/api/pages/fortnite-game/spark-tracks). The launcher fetches the same catalog for everyone, caches only public song fields, and refreshes it in the background. Missing artwork uses the game icon. Unknown songs show normal mode information until the catalog resolves them.

The native launcher contains a lightweight local Discord IPC client, using the public Fortnite RPC application identity `432980957394370572`, verified against Discord's [application metadata](https://discord.com/api/v10/applications/432980957394370572/rpc). Its old registered `fortnite` image is the blue F. Rich Presence instead uses the same current purple F as the installed app, published as a standard PNG at a pinned public repository revision (`Assets/FortniteRPC.png`), using Discord's documented external-image URL support. This changes only `assets.large_image`, not the app/installer icons or the IPA. This is a custom integration, not Epic's original integration or an endorsement. Discord's newer detectable-game identity is not substituted for the RPC identity.

The accessory launcher stays alive while its game process runs. It sends resolved public experience/variant titles, the observed lifecycle phase, launch/match timestamp, artwork, observed party counts and an explicitly confirmed pass badge when available. Lobby/match transitions come from current-launch world-loading events in the local game log, read in bounded 256 KB chunks (8 MB per poll, at most 64 MB of startup history). Rotation and in-place rewrites are detected. Missing/unreadable/ambiguous logs fall back to generic `Playing`; no match statistics, mode or party size are invented. Epic account names, tokens, server addresses, raw log text and join secrets are never sent. The embedded IPA and third-party libraries are not changed by RPC.

Discord must be running with activity sharing enabled. The integration does not change Discord's privacy settings or request an OAuth/account token. Discord absence or a protocol failure does not block game startup; it retries in the background. The monitor acknowledges local activity/clear responses and disconnects when the game ends. An IPC acknowledgment is not proof that a remote friend can see the card.

Handshake-only diagnostics (no game launch or activity publication):

```sh
/Applications/Fortnite.app/Contents/MacOS/Fortnite --discord-rpc-check
```

To disable this integration on subsequent launches:

```sh
defaults write local.fnmacinstaller.options DiscordRichPresenceEnabled -bool false
# Restore the default:
defaults write local.fnmacinstaller.options DiscordRichPresenceEnabled -bool true
```

`--no-discord-rpc` disables it for one launch. The implementation follows Discord's [documented IPC framing and SET_ACTIVITY command](https://docs.discord.com/developers/topics/rpc). `Tests/discord-tests.sh` uses synthetic logs and a private mock socket, never fabricated activity on a real Discord account.

## Requirements and status

- Apple Silicon. Tested locally on an **M4 / macOS 27**; other hardware/OS versions are not verified.
- One of the four exact decrypted Fortnite 44.00 executables in `Sources/SupportedBuilds.swift` (Regular fixed, Tweaked fixed, KBM fixed or original supplied KBM). Preparation/signatures were tested; this is not a claim that every variant has been tested in an online match.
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
python3 Tools/BeginChange.py  # run before a new requested change; keeps an existing pending version
# Edit/test. Repeated unpublished changes keep the same version/build.
# When publication is requested, archive the pending changelog notes and commit.
./Tools/Publish.sh /absolute/path/to/update-private.key
```

The publisher builds/tests the app, creates the installer ZIP and compatibility ZIP, signs `update-manifest.json`, verifies the signature against the embedded public key, creates a DMG, uploads a draft release and only then makes it the latest stable release. It never uploads the private key. Do not reuse a published version/tag. `BeginChange.py` increments the patch version and build only when the current version has already been published; subsequent unpublished edits and rebuilds keep both numbers. Publication itself does not bump them. For an explicitly requested major/minor version, use `Tools/SetVersion.py VERSION BUILD` with a higher build.

## References and assets

Session storage follows [Apple's Mac keychain implementation notes](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains). [Receipt refresh can present App Store authentication](https://developer.apple.com/documentation/storekit/skreceiptrefreshrequest); the adapter reports a failure, not a successful or validated receipt.


Update verification uses [Apple CryptoKit](https://developer.apple.com/documentation/cryptokit/curve25519/signing/publickey/isvalidsignature(_:for:)) and the [GitHub release downloads](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases). Window sizing follows [AppKit's resize-increment/aspect-ratio behavior](https://developer.apple.com/documentation/appkit/nswindow/aspectratio).

Fortnite/Epic names and the game icon belong to their respective owners. The FnMac logo was supplied for this project. This project is not affiliated with Epic Games or Apple. No license to third-party game code/assets is granted here.

## Startup loading and replacement (1.5.4)

New installations load the three local compatibility adapters through ordinary executable dependencies rather than `DYLD_INSERT_LIBRARIES`. This preserves the executable at dyld image index zero, avoiding the corrected IPA's observed initialization crash when its library reads executable-relative data from image zero. Only validated zero-filled Mach-O header padding is used; executable section bytes and third-party library implementations are not changed by the linkage step. Relative paths keep the application relocatable.

Legacy installations without the affected library retain environment-based adapter loading. An older corrected-IPA installation requires one reinstall with 1.5.4: compatibility updates deliberately do not rewrite the embedded executable. Opening the embedded application directly also loads the linked adapters in new installations.

Replacement prepares and signs the complete new app before touching the existing one. The previous app is moved to a private, hidden `.noindex` transaction backup and restored if installation or verification fails. After success, that temporary previous app is removed. Download containers, preferences and keychain items are not deleted; a changed game signature or expired credentials can still require sign-in. Other copies such as `Fortnite (2).app` are not automatically deleted. CLI confirmation is `--patch IPA OUTPUT --replace`.

### Finder startup and session discovery
The game now announces its nonsecret container UUID to the native bootstrap using per-launch Darwin-notification state. This removes the dependency on protected container metadata when opening from Finder. The native socket still checks both UID and exact game PID before any fixed-service keychain request. Malformed announcements and symlink paths are rejected. No password data is sent through notifications.

Lifecycle/status-only diagnostics are bounded at `~/Library/Logs/FnMacInstaller/Startup.log`. Updating the ad-hoc native bootstrap can require renewed macOS authorization for existing encrypted entries. The installer does not change keychain ACLs or unlock the keychain.

### Session vault v2
New sessions use one native-owned encrypted macOS keychain item (`local.fnmacinstaller.fortnite.session.v2`), with isolated hashed identities inside a bounded, validated vault. One cancelled authorization latches across all identities until the next launch. Legacy v1 items are neither read, deleted nor granted wider access. Switching from v1 requires one Epic sign-in; game downloads remain in the existing container. Changed ad-hoc native code can still require normal macOS authorization, but no per-identity legacy-item prompts are requested by this backend.

### RPC mode recovery from Finder
The native RPC monitor now uses the current game's per-launch container-UUID announcement, just like the session bridge. It does not need to read protected container metadata to find the log. Startup retries the same verified log location if the file is not yet present. Existing ownership/symlink checks, bounded reads, current-launch timestamp filtering and the output allowlist remain.

Selected experience and playlist events supply lookup IDs; arbitrary asset-loading messages are not treated as mode selections. Unknown titles remain generic rather than reusing a previous mode or exposing a raw code.

### RPC first-person title and queue cancellation
Mode names are resolved dynamically, without a compiled enum or playlist-ID/name table. The selected public experience code is resolved against [Epic’s public Fortnite Data API](https://api.fortnite.com/ecosystem/v1/docs/); playlist variant names come from the complete [Fortnite-API catalog](https://fortnite-api.com/v1/playlists?language=en), a separate community service. Both are fetched asynchronously with an ephemeral HTTP session and a bounded local public-metadata cache. No Epic/Apple login, game cookies or account tokens are used. Late results are keyed by the requested code and cannot replace a newer selection. Unknown/unavailable names fall back to `Fortnite`, never a guessed title or raw identifier. The resulting labels use current published game metadata; they are not claimed to be the exact wording of Epic’s original Discord integration. Queue cancellation handles the observed client unregister and ReadyUp cancellation events; old coordinator callbacks and normal post-assignment unregister do not erase newer queues or an active match.

The native RPC monitor holds a process-scoped user-initiated activity while monitoring to keep background timer updates timely. Idle system sleep remains allowed; no global power preference is changed. The lease is released when monitoring ends. Bounded status-only RPC acknowledgements are available in Startup.log; account data and raw events are not logged.


### Options: Discord Rich Presence

`Options…` includes `Enable Discord Rich Presence`, enabled by default. Changes apply on the next game launch, not midway through a match. The UI persists this choice in the shared options domain and mirrors it to the legacy launcher preference so existing installed clients can also disable RPC on their next launch. A previously saved legacy disabled choice is migrated, not silently enabled. `--no-discord-rpc` still overrides the preference for one launch. `Reset to Defaults` enables both title-bar controls and RPC; explicit title-bar choices are otherwise preserved.

The RPC card displays the resolved experience title alone when available. A playlist title is only a fallback when the experience title is unknown; it is not appended as a second mode. This is generic formatting, not a hardcoded exception for a named playlist.

### Continue Run movie-path compatibility

The installer now packages the tested read-only fallback for the three BrightCalm transition movies. It handles the observed virtual and normalized absolute asset paths, retries only `ENOENT` reads and preserves unrelated files, writes and other errors. Original function addresses are held outside rebindable import slots to avoid the reproduced recursion with KBM file hooks. The installed game was confirmed to continue successfully with zero Bink open errors; the installer regression tests cover file reads and hook coexistence, not a claim about every future game build. This is a filesystem compatibility adapter; it does not force server readiness or hide the waiting UI.

### v1.6.7 performance cleanup

The window adapter skips redundant drawable rebuilds and moves bounded resize-log file writes off the main thread. The movie adapter avoids constructing unrelated movie paths for ordinary file misses, while preserving the tested Continue Run fallback. No graphics-quality or FPS cap is applied. These optimizations are not a confirmed fix for the prolonged stutters reported on some M2 Macs. Existing game downloads and session data are preserved.

Performance settings (1.6.8)
From 2.1.2, VSync and lobby/match FPS settings belong to Fortnite. The installer no longer exposes a frame-pacing toggle or rewrites those settings at startup, including when an older launcher passes an enabled flag. Existing INI values are left unchanged. Earlier pacing backups are retained; the installer does not restore them over your current choice. Shader compilation, downloads and hardware limits can still cause stalls.

### Compatibility profiles

Settings → **Compatibility Profile** switches the next-launch feature set without reinstalling the IPA or redownloading maps:

- **Recommended (current)**: adds the latest compatibility improvements.
- **Classic (1.6.0-style)**: adds the core Mac compatibility feature set.
- **1.6.1 (Temporary)**: adds the 1.6.1-style window refresh and native title-bar method.
- **1.6.2 (Temporary)**: adds the 1.6.2-style window refresh and native title-bar method.
- **1.6.3 (Temporary)**: adds the 1.6.3-style window refresh and transparent title-bar overlay.
- **1.6.4 (Temporary)**: adds the 1.6.4-style window refresh method for temporary compatibility testing.
- **Continue Run (1.6.5-style)**: adds the Continue Run / Infinites transition fix.

These are curated feature sets in one current runtime, **not exact historical binaries** or a guaranteed performance fix. Session storage, audio, input and RPC implementations remain current in every profile. The temporary 1.6.1–1.6.4 profiles select their shared forced drawable refresh on window changes, without rebuilding an unchanged surface on each timer tick; current bounded background diagnostics are retained. It uses the pre-Continue-Run feature set and leaves saved VSync settings unchanged. Profile schema 3 triggers a component-only update for older runtimes before this new policy can be selected. The shared preference survives installer/game-component updates. Select a profile and press **Apply Profile**; an already running game is unaffected until its next launch. Reset to Defaults selects Recommended again.

For an existing installation without profile support, select its outer Fortnite.app and quit the game before Apply Profile. The installer performs a one-time, verified, transactional replacement of only the bundled bootstrap and three compatibility adapters. It keeps the embedded game executable, downloaded data and session vault untouched, rejects a newer runtime/different update key, and rolls back on failure. Later switches only save a preference and do not re-sign the application. No historical release downloads or extra IPAs are needed.

The version tags have identical frame/title-bar code for 1.6.1/1.6.2 and for 1.6.3/1.6.4. Those profile pairs therefore share window behavior; current session/RPC components stay in use. They are window-method comparisons, not exact historical full-runtime or old-vault tests.
