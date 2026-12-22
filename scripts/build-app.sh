#!/bin/sh
# Builds build/app.noindex/Sekisho.app, signed with the local "Sekisho Self-Signed" identity (created on first run).
# Needs only Command Line Tools (macOS 26 SDK or later).
# ".noindex" keeps Spotlight/Launchpad from listing this copy next to the installed one in /Applications.
set -e
cd "$(dirname "$0")/.."
APP=build/app.noindex/Sekisho.app

# This build replaces the app in build/, which breaks a copy running from there (perhaps with the VPN up). So that one
# is quit first with QUIT_RUNNING=1, the way ⌘Q does it, and otherwise nothing is built. --can-replace only asks.
running() { pgrep -f "$PWD/$APP/Contents/MacOS/SSTPClient" || true; }
if [ -n "$(running)" ] && [ "$QUIT_RUNNING" != 1 ]; then
  echo "Sekisho is running from build/. Quit it first (this disconnects the VPN), or use: scripts/check.sh --open" >&2
  exit 1
fi
[ "$1" != --can-replace ] || exit 0

# selftest needs a debug build (@testable), so build only the shipped products. Universal: Apple silicon and Intel,
# one build per architecture joined by lipo (a single multi-arch `swift build` needs Xcode). Each architecture is
# copied out right away: some SwiftPM versions put both in the same output directory.
rm -rf build/arch && mkdir -p build/arch
# macOS draws Liquid Glass only in apps whose binary names the 26 SDK or later, and SwiftPM's current build system
# records the deployment target there instead of the SDK
SDK=$(xcrun --show-sdk-version)
for ARCH in arm64 x86_64; do
  swift build -c release --arch $ARCH --product SSTPClient \
    -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker "$SDK"
  swift build -c release --arch $ARCH --product sstpd
  BIN=$(swift build -c release --arch $ARCH --show-bin-path)
  mkdir -p build/arch/$ARCH && cp "$BIN/SSTPClient" "$BIN/sstpd" build/arch/$ARCH/
done
# Only a build at a clean tag can be released (release.sh needs the tag v$VERSION). BUILD = commit count, so Sparkle
# sees every release as newer.
VERSION=$(scripts/version.sh)
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 0)
SIGN_ID="Sekisho Self-Signed"
KC=$(scripts/make-signing-identity.sh)

for PID in $(running); do
  osascript -l JavaScript -e 'ObjC.import("AppKit")' \
    -e '$.NSRunningApplication.runningApplicationWithProcessIdentifier('"$PID"').terminate' >/dev/null
done
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -n "$(running)" ] || break; sleep 1; done # it disconnects first, at most 5 s
[ -z "$(running)" ] || { echo "Sekisho did not quit; nothing was replaced" >&2; exit 1; }
rm -rf build/app.noindex # also drops apps built under older names
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
lipo -create build/arch/arm64/SSTPClient build/arch/x86_64/SSTPClient -output "$APP/Contents/MacOS/SSTPClient"
lipo -create build/arch/arm64/sstpd build/arch/x86_64/sstpd -output "$APP/Contents/Resources/sstpd"
cp scripts/install-daemon.sh scripts/uninstall-daemon.sh "$APP/Contents/Resources/"
cp -R Localization/*.lproj "$APP/Contents/Resources/"
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework" # already universal
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/SSTPClient"

# icon: render 1024px master, downscale into an .iconset, pack with iconutil
ART=build/art
rm -rf "$ART" && mkdir -p "$ART/AppIcon.iconset"
swift scripts/make-art.swift "$ART"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ART/icon_1024.png" --out "$ART/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$ART/icon_1024.png" --out "$ART/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ART/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>SSTPClient</string>
  <key>CFBundleIdentifier</key><string>moe.hiiruki.sekisho</string>
  <key>CFBundleName</key><string>Sekisho</string>
  <key>CFBundleDisplayName</key><string>Sekisho</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>id</string><string>ja</string></array>
  <key>NSHumanReadableCopyright</key><string>© 2026 Hiiruki · hiiruki.moe</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>SUFeedURL</key><string>https://github.com/hiiruki/sekisho-vpn/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>ihtVbJ2XI0OMficqNIOKwJZu2gksfGDBJLqu2LDZjQM=</string>
  <key>SURequireSignedFeed</key><true/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>
  <key>NSLocationUsageDescription</key><string>Sekisho reads the Wi-Fi name to connect automatically outside your trusted networks.</string>
  <key>NSLocationWhenInUseUsageDescription</key><string>Sekisho reads the Wi-Fi name to connect automatically outside your trusted networks.</string>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>moe.hiiruki.sekisho</string>
    <key>CFBundleURLSchemes</key><array><string>sekisho</string></array>
  </dict></array>
  <key>UTExportedTypeDeclarations</key><array><dict>
    <key>UTTypeIdentifier</key><string>moe.hiiruki.sekisho.profile</string>
    <key>UTTypeDescription</key><string>Sekisho VPN Profile</string>
    <key>UTTypeConformsTo</key><array><string>public.json</string></array>
    <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>sekisho</string></array></dict>
  </dict></array>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Sekisho VPN Profile</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSHandlerRank</key><string>Owner</string>
    <key>LSItemContentTypes</key><array><string>moe.hiiruki.sekisho.profile</string></array>
  </dict></array>
</dict></plist>
EOF

# Sparkle's own helpers keep the plain signature; the app and the root helper get the hardened runtime, which blocks
# DYLD_* injection: the helper trusts the app by its signature, so code injected into it must not be possible
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for c in "$SPARKLE"/XPCServices/*.xpc "$SPARKLE/Autoupdate" "$SPARKLE/Updater.app" "$APP/Contents/Frameworks/Sparkle.framework"; do
  codesign --force --keychain "$KC" -s "$SIGN_ID" "$c"
done
codesign --force --keychain "$KC" -s "$SIGN_ID" -o runtime -i moe.hiiruki.sekisho.helper "$APP/Contents/Resources/sstpd"
codesign --force --keychain "$KC" -s "$SIGN_ID" -o runtime --entitlements scripts/Sekisho.entitlements "$APP"
echo "Built $APP  (open it, then click 'Install Helper…' once)"
