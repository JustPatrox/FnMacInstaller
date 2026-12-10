#!/bin/sh
set -eu
SOURCE_REPO="AlexGRDev/FnMacNativePort"
TARGET_REPO="AlexGRDev/FnMacInstaller"
DRY_RUN=0
SOURCE_TAG=""
usage() { printf 'Usage: SyncBypass.sh [--dry-run] [--source-tag TAG]\n' >&2; exit 64; }
while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --source-tag) [ "$#" -ge 2 ] || usage; SOURCE_TAG="$2"; shift ;;
    *) usage ;;
  esac
  shift
done
die() { printf 'SYNC_BYPASS_FAILED: %s\n' "$1" >&2; exit 1; }
command -v gh >/dev/null 2>&1 || die "gh is not installed."
gh auth status >/dev/null 2>&1 || die "gh is not authenticated."
[ "$(gh api "repos/$TARGET_REPO" --jq .private)" = false ] || die "$TARGET_REPO is not public."
if [ "$DRY_RUN" -eq 0 ]; then
  [ "$(gh api "repos/$TARGET_REPO" --jq .permissions.push)" = true ] || die "The authenticated account cannot publish to $TARGET_REPO."
fi
if [ -z "$SOURCE_TAG" ]; then
  SOURCE_TAG="$(gh release view --repo "$SOURCE_REPO" --json tagName --jq .tagName)" || die "Could not read the latest $SOURCE_REPO release."
fi
WORK="$(mktemp -d "${TMPDIR:-/tmp}/FnMacSyncBypass.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
mkdir "$WORK/source" "$WORK/target"
gh release download "$SOURCE_TAG" --repo "$SOURCE_REPO" --dir "$WORK/source" --pattern 'FnMacBypass-V*.dylib' --pattern 'FnMacBypass-V*.dylib.sha256' || die "Could not download the bypass assets of $SOURCE_REPO $SOURCE_TAG."
set -- "$WORK/source"/FnMacBypass-V*.dylib
[ "$#" -eq 1 ] && [ -f "$1" ] || die "$SOURCE_REPO $SOURCE_TAG must contain exactly one FnMacBypass-V*.dylib."
DYLIB="$1"
NAME="$(basename "$DYLIB")"
VERSION="$(printf '%s' "$NAME" | sed -n 's/^FnMacBypass-V\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)\.dylib$/\1/p')"
[ -n "$VERSION" ] || die "$NAME does not follow FnMacBypass-VX.Y.Z.dylib."
CHECKSUM="$DYLIB.sha256"
[ -f "$CHECKSUM" ] || die "$SOURCE_REPO $SOURCE_TAG has no $NAME.sha256 asset."
EXPECTED="$(awk 'NR==1{print tolower($1)}' "$CHECKSUM")"
printf '%s' "$EXPECTED" | grep -Eq '^[0-9a-f]{64}$' || die "$NAME.sha256 does not contain a valid SHA-256 digest."
ACTUAL="$(shasum -a 256 "$DYLIB" | awk '{print $1}')"
[ "$ACTUAL" = "$EXPECTED" ] || die "$NAME SHA-256 mismatch: expected $EXPECTED, got $ACTUAL."
/usr/bin/file -b "$DYLIB" | grep -q 'Mach-O.*dynamically linked shared library.*arm64' || die "$NAME is not an arm64 Mach-O dylib."
SIZE="$(stat -f %z "$DYLIB")"
TARGET_TAG="bypass-V$VERSION"
printf 'SOURCE=%s %s\nASSET=%s size=%s sha256=%s\nSHA256=VERIFIED\nTARGET=%s %s\n' "$SOURCE_REPO" "$SOURCE_TAG" "$NAME" "$SIZE" "$ACTUAL" "$TARGET_REPO" "$TARGET_TAG"
if gh release view "$TARGET_TAG" --repo "$TARGET_REPO" >/dev/null 2>&1; then
  gh release download "$TARGET_TAG" --repo "$TARGET_REPO" --dir "$WORK/target" --pattern "$NAME" >/dev/null 2>&1 || die "$TARGET_REPO $TARGET_TAG exists without $NAME; fix it by hand."
  [ "$(shasum -a 256 "$WORK/target/$NAME" | awk '{print $1}')" = "$ACTUAL" ] || die "$TARGET_REPO $TARGET_TAG already exists with a different $NAME."
  printf 'TARGET_RELEASE=ALREADY_SYNCED\n'
  exit 0
fi
if [ "$DRY_RUN" -eq 1 ]; then
  printf 'TARGET_RELEASE=MISSING\nDRY_RUN=nothing uploaded\n'
  exit 0
fi
gh release create "$TARGET_TAG" "$DYLIB" "$CHECKSUM" --repo "$TARGET_REPO" --draft --latest=false --title "FnMacBypass V$VERSION" --notes "FnMacBypass V$VERSION from $SOURCE_REPO $SOURCE_TAG. SHA-256 $ACTUAL. Downloaded by FnMacInstaller at install time." >/dev/null
gh release edit "$TARGET_TAG" --repo "$TARGET_REPO" --draft=false --latest=false >/dev/null
URL="https://github.com/$TARGET_REPO/releases/download/$TARGET_TAG/$NAME"
curl -fsSL -A FnMacInstaller -o "$WORK/target/public-$NAME" "$URL" || die "$URL is not downloadable without authentication."
[ "$(shasum -a 256 "$WORK/target/public-$NAME" | awk '{print $1}')" = "$ACTUAL" ] || die "$URL does not match the verified SHA-256."
printf 'PUBLISHED=%s\nPUBLIC_DOWNLOAD=VERIFIED\n' "$URL"
