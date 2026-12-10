# Project workflow

## Version lifecycle

- Before starting a new requested source/UI change, run `python3 Tools/BeginChange.py` from this repository. It checks the latest published GitHub release, not merely a local tag.
- If a higher, unpublished working version already exists, retain that exact version and build for all pending edits, fixes, tests and rebuilds. Do not increment for each file or intermediate build.
- After that version is successfully published, the next requested change starts the next patch version and increments the internal build once. For example: published 2.0.1 (38) → pending 2.0.2 (39); keep 2.0.2 until publication; the next change then starts 2.0.3 (40).
- Keep both resource Info.plists, the preparation-report version and the README working-version marker synchronized via `Tools/SetVersion.py`. Rebuild the installer before claiming its displayed version changed. Do not change the installed game's version merely to update installer UI.
- Rebuilding or publishing an already prepared version must not call BeginChange again to invent another release. Before publishing, archive its pending changelog notes under that version in the same source commit; publishing itself does not bump the version.
- Publish only when the user requests it. Do not push, create a tag/release, or change the update channel just because a version was prepared.
- No code comments in any new or modified code.
- Commit messages: never include `Co-Authored-By:` lines or any reference to Claude, AI, an assistant or a co-author. Clean, direct messages without co-author trailers.

- On a failed/offline release lookup, verify the actual published release before using `--published-tag`; do not assume a local/draft tag was published.

## Disclosure click areas

- Every collapsible section must use the shared full-row disclosure control, including Advanced, Compatibility profile, Diagnostics and future sections.
- The chevron, label and empty trailing area must all toggle the section. Use a minimum row height of 32 points before UI scaling; retain native keyboard activation, focus and accessibility state.
- Verify the left, center and right click regions whenever adding or modifying a disclosure. Never use a chevron-only or label-only hit area.
