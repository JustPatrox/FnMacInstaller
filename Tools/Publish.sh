#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"
[ "$#" -eq 1 ] && [ -f "$1" ] || { printf 'Usage: Publish.sh /absolute/path/to/update-private.key\n' >&2; exit 64; }
KEY="$1"
PUBLISHERS="${FNMAC_PUBLISHERS:-justpatrox alexgrdev}"
PUBLISHER="$(gh api user --jq .login | tr '[:upper:]' '[:lower:]')"
case " $PUBLISHERS " in *" $PUBLISHER "*) ;; *) printf 'Authenticate as an authorized publisher first (%s).\n' "$PUBLISHERS" >&2; exit 1 ;; esac
[ -z "$(git status --porcelain --untracked-files=normal)" ] || { printf 'Commit the source/version changes first.\n' >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Installer-Info.plist)"
TAG="v$VERSION"
if gh release view "$TAG" --repo JustPatrox/FnMacInstaller >/dev/null 2>&1; then printf 'Release exists; choose a new version and build.\n' >&2; exit 1; fi
./BUILD.sh
./Tests/run-tests.sh
DIST="$ROOT/dist/$VERSION";mkdir -p "$DIST"
python3 Tools/PackageRelease.py --key "$KEY" --out "$DIST"
./BUILD_DMG.sh "$DIST/FnMacInstaller-$VERSION.dmg"
git tag -a "$TAG" -m "FnMacInstaller $VERSION"
git push origin HEAD "$TAG"
gh release create "$TAG" --repo JustPatrox/FnMacInstaller --verify-tag --draft --title "FnMacInstaller $VERSION" --notes "Installer and compatibility fixes. Update manifests are Ed25519-signed."
gh release upload "$TAG" --repo JustPatrox/FnMacInstaller "$DIST/FnMacInstaller-$VERSION.dmg" "$DIST/FnMacInstaller-$VERSION.zip" "$DIST/FnMacCompatibility-$VERSION.zip" "$DIST/update-manifest.json" "$DIST/update-manifest.sig"
gh release edit "$TAG" --repo JustPatrox/FnMacInstaller --draft=false --latest
