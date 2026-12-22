#!/bin/sh
# Run this before pushing: selftest, universal app and DMG, then the checks CI makes on them. CI runs this same script
# (.github/workflows/e2e.yml), so what passes here fails there only for the runner's macOS or Xcode. The real tunnel
# test (scripts/e2e.sh) needs a VPN server and stays with CI.
#   --open   then open the new app; a copy running from build/ is quit first, which disconnects its VPN
set -e
cd "$(dirname "$0")/.."
case "$1" in
  "") ;;
  --open) export QUIT_RUNNING=1 ;;
  *) echo "usage: scripts/check.sh [--open]" >&2; exit 2 ;;
esac
APP=build/app.noindex/Sekisho.app
BIN=$APP/Contents/MacOS/SSTPClient
ok() { echo "ok: $1"; }
fail() { echo "FAILED: $1" >&2; exit 1; }

scripts/build-app.sh --can-replace # now rather than after minutes of compiling

# `swift run` is SIGKILLed on the CI runners; the binary itself is fine
swift build --product selftest
"$(swift build --show-bin-path)/selftest" || fail "selftest"
ok "selftest"

scripts/version-test.sh || fail "version numbers"
ok "version numbers"

scripts/make-dmg.sh

for f in "$BIN" "$APP/Contents/Resources/sstpd"; do
  for a in arm64 x86_64; do lipo "$f" -verify_arch $a || fail "$f has no $a half"; done
done
ok "universal: arm64 and x86_64"

vtool -show-build "$BIN" | awk '$1 == "sdk" { n++; if ($2 + 0 < 26) bad = 1 } END { exit bad || n != 2 }' ||
  fail "the app is not marked as built with the macOS 26 SDK or later, so macOS would not draw Liquid Glass"
ok "SDK recorded in both architectures"

codesign --verify --deep --strict "$APP" || fail "code signature"
codesign -dv "$APP" 2>&1 | grep -q "flags=.*runtime" || fail "the hardened runtime is off"
ok "signature and hardened runtime"

"$APP/Contents/Resources/sstpd" 2>&1 | grep -q "must run as root" || fail "the helper does not start"
ok "helper starts"

# A copy under its own bundle id, with a sample profile, so it leaves this Mac's profiles alone. No helper is behind the
# socket, so it cannot touch a VPN.
ID=moe.hiiruki.sekisho.check
TMP=$(mktemp -d)
cleanup() {
  set +e
  kill "$PID" 2>/dev/null
  wait "$PID" 2>/dev/null # it still writes its settings while quitting
  defaults delete $ID >/dev/null 2>&1
  rm -rf "$TMP"
}
trap cleanup EXIT
ditto "$APP" "$TMP/Sekisho.app"
plutil -replace CFBundleIdentifier -string $ID "$TMP/Sekisho.app/Contents/Info.plist"
codesign --force --keychain "$(scripts/make-signing-identity.sh)" -s "Sekisho Self-Signed" -o runtime \
  --entitlements scripts/Sekisho.entitlements "$TMP/Sekisho.app" 2>/dev/null
defaults write $ID profiles -data "$(printf '[{"name":"Check","server":"vpn.hiiruki.moe"}]' | xxd -p | tr -d '\n')"
defaults write $ID shortcut -data 6e756c6c # "null": no global shortcut
SSTPD_SOCKET=/nonexistent "$TMP/Sekisho.app/Contents/MacOS/SSTPClient" -SUEnableAutomaticChecks NO >/dev/null 2>&1 & PID=$!
sleep 10
kill -0 "$PID" 2>/dev/null || fail "the app quit or crashed within 10 s"
defaults read $ID selectedProfile >/dev/null 2>&1 || fail "the app hangs while starting" # stored once it is set up
ok "app starts and stays up"

echo "All checks passed: Sekisho $(scripts/version.sh), $(ls build/*.dmg)"
if [ "$1" = --open ]; then
  open "$APP"
  # the signature has no Apple team id, so macOS ties saved passwords to one exact build
  echo "The first connection of each build asks for access to the saved VPN password: choose Always Allow."
fi
