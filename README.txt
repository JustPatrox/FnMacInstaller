FnMacInstaller

1. Drag FnMacInstaller.app to Applications.
2. Eject this disk image and open FnMacInstaller from Applications.
3. Drop your original Fortnite 44.00 KBM IPA onto the window.
4. The default output is /Applications/Fortnite.app. Choose Output… can change it.
5. Choose Open, Open Folder or Done when installation finishes.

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

Updates are verified with Ed25519 signatures and SHA-256. The embedded public key
belongs to this project's update channel: https://github.com/JustPatrox/FnMacInstaller
No Apple ID, Sideloadly or PlumeImpactor is required. Local ad-hoc signing is used:
this is still a sideloaded installation, not an unsigned application.
No global macOS protections are disabled. Microphone / voice chat are not enabled
by the playback-audio fix. You supply the game IPA; no game binary is included here.
