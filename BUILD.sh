#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
APP="$PWD/FnMacInstaller.app"
WORK="${TMPDIR:-/tmp}/FnMacInstallerBuild-$$"
trap 'rm -rf "$WORK"' EXIT HUP INT TERM
mkdir -p "$WORK/module-cache" "$APP/Contents/MacOS" "$APP/Contents/Resources"
SDK="$(xcrun --show-sdk-path)"
GAME="$APP/Contents/Resources/Fortnite.app"
mkdir -p "$GAME/Contents/MacOS" "$GAME/Contents/Resources"
# Remove only the generated, obsolete v1.1 template, not an installed game.
if [ -d "$APP/Contents/Resources/Play Fortnite.app" ]; then rm -rf "$APP/Contents/Resources/Play Fortnite.app"; fi
cp Resources/Installer-Info.plist "$APP/Contents/Info.plist"
cp /System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns "$APP/Contents/Resources/IPAArchive.icns"
cp Resources/Fortnite-Info.plist "$GAME/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources/ThirdPartyNotices"
cp THIRD_PARTY_NOTICES/FnMacAssistant.txt "$APP/Contents/Resources/ThirdPartyNotices/"
cp Assets/fnmaclogo.png "$APP/Contents/Resources/fnmaclogo.png"
cp Assets/Run.jpg Assets/Launcher.jpg Assets/Hammer.jpg "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/TestedIPAs/signatures"
cp TestedIPAs/registry.json "$APP/Contents/Resources/TestedIPAs/registry.json"
cp TestedIPAs/signatures/*.sig "$APP/Contents/Resources/TestedIPAs/signatures/"
cp Assets/UpdatePublicKey.bin "$APP/Contents/Resources/UpdatePublicKey.bin"
cp Assets/UpdatePublicKey.bin "$GAME/Contents/Resources/UpdatePublicKey.bin"
cp Assets/UpdatePublicKey-macbook.bin "$APP/Contents/Resources/UpdatePublicKey-macbook.bin"
cp Assets/UpdatePublicKey-macbook.bin "$GAME/Contents/Resources/UpdatePublicKey-macbook.bin"
make_icon() {
 SOURCE="$1"; NAME="$2"; TARGET="$3"
 SET="$WORK/$NAME.iconset"; mkdir -p "$SET"
 for SIZE in 16 32 128 256 512; do
   /usr/bin/sips -z "$SIZE" "$SIZE" "$SOURCE" --out "$SET/icon_${SIZE}x${SIZE}.png" >/dev/null
   DOUBLE=$((SIZE * 2))
   /usr/bin/sips -z "$DOUBLE" "$DOUBLE" "$SOURCE" --out "$SET/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
 done
 /usr/bin/iconutil -c icns "$SET" -o "$TARGET"
}
make_icon Assets/fnmaclogo.png FnMacInstaller "$APP/Contents/Resources/FnMacInstaller.icns"
make_icon Assets/Fortnite.png Fortnite "$GAME/Contents/Resources/Fortnite.icns"
xcrun clang -O2 -arch arm64 -mmacosx-version-min=13.1 -fobjc-arc -isysroot "$SDK" -c Sources/SessionDiscovery.m -o "$WORK/SessionDiscovery.o"
cp Sources/Fortnite.swift "$WORK/main.swift"
xcrun clang -O2 -arch arm64 -mmacosx-version-min=13.1 -fobjc-arc -Wno-deprecated-declarations -isysroot "$SDK" -c Sources/SessionStore.m -o "$WORK/SessionStore.o"
xcrun swiftc -O -sdk "$SDK" -target arm64-apple-macos13.1 -module-cache-path "$WORK/module-cache" -import-objc-header Sources/SessionStore.h Sources/ReleaseUpdater.swift Sources/AdapterLoader.swift Sources/DiscordRPC.swift Sources/Options.swift Sources/StartupDiagnostics.swift Sources/SessionBroker.swift "$WORK/SessionStore.o" "$WORK/SessionDiscovery.o" "$WORK/main.swift" -framework Security -o "$GAME/Contents/MacOS/Fortnite"
xcrun clang -isysroot "$SDK" -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -Wno-deprecated-declarations -framework Foundation -framework Security -install_name @rpath/FnMacMemoryCompat.dylib Sources/MemoryCompat.c Sources/SessionDiscovery.m Sources/SessionCompat.m Sources/StoreCompat.m Sources/ProcessScope.m -o "$GAME/Contents/Resources/FnMacMemoryCompat.dylib"
xcrun clang -isysroot "$SDK" -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -framework Foundation -framework AppKit -framework QuartzCore -install_name @rpath/FnMacFrameCompat.dylib Sources/FrameCompat.m Sources/FramePacing.m Sources/ProcessScope.m Sources/PointerCompat.m Sources/TitleBarCompat.m -o "$GAME/Contents/Resources/FnMacFrameCompat.dylib"
xcrun clang -isysroot "$SDK" -dynamiclib -arch arm64 -mmacosx-version-min=13.1 -O2 -fobjc-arc -framework Foundation -lz -install_name @rpath/FnMacAudioCompat.dylib Sources/AudioCompat.m Sources/MovieCompat.m Sources/FestivalDefaults.m Sources/ProcessScope.m -o "$GAME/Contents/Resources/FnMacAudioCompat.dylib"
for LIB in "$GAME/Contents/Resources/"*.dylib; do /usr/bin/codesign --force --sign - --timestamp=none "$LIB"; done
/usr/bin/codesign --force --sign - --timestamp=none --entitlements Resources/Fortnite.entitlements "$GAME"
cp Sources/Installer.swift "$WORK/main.swift"
xcrun swiftc -O -sdk "$SDK" -target arm64-apple-macos13.1 -module-cache-path "$WORK/module-cache" Sources/ReleaseUpdater.swift Sources/SupportedBuilds.swift Sources/ExperimentalIPA.swift Sources/IPADownload.swift Sources/OptionalDylibs.swift Sources/InstallerDylibsUI.swift Sources/InstallerScale.swift Sources/InstallerDisclosure.swift Sources/InstallerChrome.swift Sources/InstallerUpdatePreferences.swift Sources/InstallerUpdatesUI.swift Sources/InstallerProfilesUI.swift Sources/InstallerRepairUI.swift Sources/InstalledGameRepair.swift Sources/InstalledRuntimeUpdate.swift Sources/GameDiagnostics.swift Sources/InstallerDiagnosticsUI.swift Sources/CompatibilityRuntime.swift Sources/InstallerPages.swift Sources/InstallerProgress.swift Sources/AdapterLoader.swift Sources/InstallTransaction.swift Sources/Options.swift "$WORK/main.swift" -o "$APP/Contents/MacOS/FnMacInstaller"
# Strip only Finder metadata/resource forks disallowed by codesign from this build copy.
# Preserve quarantine and all original source files/attributes.
/usr/bin/xattr -rd com.apple.FinderInfo "$APP" 2>/dev/null || true
/usr/bin/xattr -rd com.apple.ResourceFork "$APP" 2>/dev/null || true
/usr/bin/codesign --force --sign - --timestamp=none "$APP"
/usr/bin/codesign --verify --deep --strict "$APP"
printf 'BUILD_OK: FnMacInstaller %s (self-contained app; signed update support)\n' "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
