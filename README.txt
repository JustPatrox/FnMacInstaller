FnMacInstaller 2.0.3 (40), local candidate: reduces redundant title-bar observer work. Game performance still needs real-play validation. Supports the tested Fortnite 44.00.1 Regular, Tweaked and KBM IPAs. Settings > Installation adds optional experimental installation for untested Fortnite builds, off by default; structural, encryption, unique patch-location and signature checks remain in force. Settings > Diagnostics can launch/record a lightweight local report; Control-Option-L marks a stutter while recording. See README.md for details.

FnMacInstaller

1. Drag FnMacInstaller.app to Applications.
2. Eject this disk image and open FnMacInstaller from Applications.
3. Use Install Fortnite to download and install a catalog IPA, or Use my IPA to choose/drop an existing file and press Install IPA.
4. The default output is /Applications/Fortnite.app. Change… can choose another destination.
5. If Fortnite.app already exists, quit it and choose Replace (or Cancel).
6. Choose Open, Open Folder or Done when installation finishes.

Open Fortnite.app normally to play; no separate PlayFn app is needed.
The game and three compatibility adapters are contained inside that one application.
The window can resize independently in width and height (480x320 minimum), with
rendering refreshed automatically rather than staying stretched.

The installer checks GitHub Releases automatically and offers verified installer
updates. Check for Updates… forces a check. Fortnite checks for signed compatibility
fixes at startup, at most once every six hours, and applies them before starting the
game. These patch updates preserve the embedded game and its account/cache container.
A network failure leaves the existing installation usable. Automatic patch updates
use APFS clones; use an APFS destination for this feature.

Updates are verified with Ed25519 signatures and SHA-256. Two embedded public keys are
trusted: the update channel key of https://github.com/JustPatrox/FnMacInstaller and the
AlexGRDev key authorized by JustPatrox. A manifest signed by any other key is rejected.
No Apple ID, Sideloadly or PlumeImpactor is required. Local ad-hoc signing is used:
this is still a sideloaded installation, not an unsigned application.
No global macOS protections are disabled. Microphone / voice chat are not enabled
by the playback-audio fix. You supply the game IPA; no game binary is included here.

Session-storage compatibility uses the encrypted native macOS keychain when the
ad-hoc Catalyst process cannot save a generic-password item with the iOS API.
Version 1.6.3 stores new sessions in one native-owned encrypted keychain vault.
When upgrading from v1.6.2 or older, sign in to Epic once. Old v1 keychain records
are kept untouched; no IPA reinstall or game-data redownload is required.
Cancelled keychain authorization is latched for the entire vault until next launch.
Normal macOS authorization can still be required after native code changes.
Explicit logout, a locked keychain or a revoked/expired Epic session can still
require sign-in. No plaintext credential cache is created.

Automatic App Store receipt refresh is declined with a StoreKit error to avoid
startup Apple ID prompts. Apple IAP is unavailable; no receipt or purchase is faked.
To force an immediate compatibility check after closing Fortnite:
open -n /Applications/Fortnite.app --args --check-updates
Only patch components are downloaded, not the IPA or game assets.

Version 1.5.3 accepts Fortnite-44.00_KBM_fixed.ipa by its exact executable hash.
For game-side fixes included in that IPA, install it with the updated installer.
The automatic compatibility update does not replace the embedded game executable
or third-party libraries. Unit tests do not simulate a successful online match.

New installations link compatibility adapters into the executable header instead
of inserting them through the launch environment. Older corrected-IPA installations
need one reinstall with 1.5.4 to receive this loading fix. Replacement restores the
previous app on failure and does not delete download folders or account stores.

Options: macOS title bar and window buttons are on by default. A separate Enable Discord Rich Presence checkbox controls RPC. Both choices apply on the next Fortnite launch; existing explicit preferences are preserved. The pass badge requires explicit user confirmation.

Version 1.6.3 fixes Finder startup/session discovery when protected container
metadata is unreadable. The game announces only its nonsecret container UUID;
password requests still use the private UID/PID-checked local socket.
The optional macOS title/buttons now overlay the game without a separate black strip.

Version 1.6.4 restores selected-mode details in Discord Rich Presence when opening
from Finder. The RPC reads the current game's detected container directly instead
of protected container metadata. Current first-person Zero Build playlists are
recognized. No new Epic sign-in or game-data reinstall is required for this RPC fix.
Normal keychain authorization can still be requested after a native signature change.

Version 1.6.5 includes the tested Continue Run movie-path compatibility fix, dynamic RPC names without an appended second playlist label, and the expanded Options window. The movie fix preserves the game executable and does not hide the waiting screen or override server readiness.

Version 1.6.7 performance cleanup

The window adapter skips redundant drawable rebuilds and moves bounded resize-log file writes off the main thread. The movie adapter avoids constructing unrelated movie paths for ordinary file misses, while preserving the tested Continue Run fallback. No graphics-quality or FPS cap is applied. These optimizations are not a confirmed fix for the prolonged stutters reported on some M2 Macs. Existing game downloads and session data are preserved.

Performance settings (1.6.8)
Recommended frame pacing is on by default: VSync is enabled at startup and lobby rendering is capped at 60 FPS (lower existing lobby limits are preserved). The match FPS setting and graphics quality are not changed. VSync may limit presentation to the display refresh rate. Disable the option to stop enforcing these settings, then adjust them in Fortnite if desired. The original INI is backed up locally as .fnmac-pacing-v1.original. This addresses measured uneven presentation and excess frontend rendering; shader compilation, downloads and hardware limits can still cause stalls.

Compatibility profiles: Settings > Compatibility Profile > Apply Profile. Recommended adds the latest compatibility improvements and configurable frame pacing; Classic (1.6.0-style) adds the core Mac compatibility feature set; 1.6.1 and 1.6.2 (Temporary) add their native title-bar/window refresh method; 1.6.3 (Temporary) adds its transparent overlay/window refresh method; 1.6.4 (Temporary) adds the 1.6.4-style window refresh method for temporary testing; Continue Run (1.6.5-style) adds the Continue Run / Infinites transition fix. These are current-runtime feature sets, not exact historical versions. Session/audio/input/RPC remain current. Existing VSync settings are not reverted. The profile is shared across supported installations and persists through updates; restarting Fortnite applies it. Older installations need a one-time component-only update while the game is closed; no IPA reinstall or map download is needed.

The temporary 1.6.4 profile uses its forced drawable refresh on window changes (not on idle timer ticks) and pre-Continue-Run feature set, with current session/RPC components and bounded background diagnostics. Schema 3 enables a component-only update from earlier profile runtimes.

Profiles 1.6.1/1.6.2 share historical window behavior, as do 1.6.3/1.6.4. The current session vault and RPC remain common; these are window-method presets rather than full historical-runtime downgrades.

2.0.1: Download progress fills by real bytes/percentage; pause/resume keep its position. Unknown lengths and installation stages use separate activity. Added temporary 1.6.1/1.6.2/1.6.3 window-method presets, for seven choices total. The shared historical-window pairs are identified in Settings; current session/audio/input/RPC components are retained.
