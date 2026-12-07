#!/bin/sh
set -eu
DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$DIR/Resources/Installer-Info.plist")"
OUT="${1:-$DIR/FnMacInstaller-$VERSION.dmg}"
case "$OUT" in /*.dmg) ;; *) printf 'Use an absolute .dmg output path.\n' >&2; exit 64;; esac
[ ! -e "$OUT" ] || { printf 'Output exists; choose a new path.\n' >&2; exit 64; }
/usr/bin/codesign --verify --deep --strict "$DIR/FnMacInstaller.app"
WORK="$(mktemp -d "${FNMAC_BUILD_WORK_ROOT:-${TMPDIR:-/tmp}}/FnMacDMG.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
mkdir -p "$WORK/Image"
/usr/bin/ditto "$DIR/FnMacInstaller.app" "$WORK/Image/FnMacInstaller.app"
/bin/ln -s /Applications "$WORK/Image/Applications"
/bin/cp "$DIR/README.txt" "$WORK/Image/READ ME.txt"
/usr/bin/hdiutil create -volname FnMacInstaller -srcfolder "$WORK/Image" -fs HFS+ -format UDZO "$OUT"
/usr/bin/hdiutil verify "$OUT"
printf 'DMG_OK: %s\n' "$OUT"
