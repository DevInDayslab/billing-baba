#!/usr/bin/env bash
# Packages a built macOS app into a real disk image (UDZO .dmg).
# Never create the .dmg with zip/ditto: macOS reports a renamed ZIP as "corrupted".
#
# Usage: scripts/package-macos-dmg.sh [path/to/billingbaba.app] [output.dmg]
#
# Optional, required for a public download that passes Gatekeeper:
#   MACOS_SIGN_IDENTITY   "Developer ID Application: <name> (<team id>)"
#   MACOS_NOTARY_PROFILE  keychain profile from `xcrun notarytool store-credentials`
#   MACOS_NOTARY_KEYCHAIN keychain holding that profile (default: the login keychain)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="${1:-$ROOT/apps/client/build/macos/Build/Products/Release/billingbaba.app}"
[[ -d "$APP" ]] || { echo "App bundle not found: $APP" >&2; exit 1; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
OUT="${2:-$ROOT/dist/BillingBaba-macOS-v$VERSION.dmg}"
IDENTITY="${MACOS_SIGN_IDENTITY:-}"
PROFILE="${MACOS_NOTARY_PROFILE:-}"
NOTARY_KEYCHAIN_ARGS=()
if [[ -n "${MACOS_NOTARY_KEYCHAIN:-}" ]]; then
  NOTARY_KEYCHAIN_ARGS=(--keychain "$MACOS_NOTARY_KEYCHAIN")
fi

if [[ -n "$PROFILE" && -z "$IDENTITY" ]]; then
  echo "MACOS_NOTARY_PROFILE needs MACOS_SIGN_IDENTITY" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
STAGED_APP="$STAGE/$(basename "$APP")"
ditto "$APP" "$STAGED_APP"
ln -s /Applications "$STAGE/Applications"

if [[ -n "$IDENTITY" ]]; then
  sign() { codesign --force --timestamp --options runtime --sign "$IDENTITY" "$@"; }
  # Inside-out: nested code first, then the app with its release entitlements
  # (which also drops the debug-only get-task-allow entitlement).
  if [[ -d "$STAGED_APP/Contents/Frameworks" ]]; then
    while IFS= read -r -d '' item; do
      sign "$item"
    done < <(find "$STAGED_APP/Contents/Frameworks" -depth \( -name '*.dylib' -o -name '*.framework' \) -print0)
  fi
  sign --entitlements "$ROOT/apps/client/macos/Runner/Release.entitlements" "$STAGED_APP"
fi

codesign --verify --deep --strict "$STAGED_APP"

mkdir -p "$(dirname "$OUT")"
hdiutil create -volname "Billing Baba" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT"

if [[ -n "$IDENTITY" ]]; then
  codesign --force --timestamp --sign "$IDENTITY" "$OUT"
fi
if [[ -n "$PROFILE" ]]; then
  xcrun notarytool submit "$OUT" --keychain-profile "$PROFILE" ${NOTARY_KEYCHAIN_ARGS[@]+"${NOTARY_KEYCHAIN_ARGS[@]}"} --wait
  xcrun stapler staple "$OUT"
  xcrun stapler validate "$OUT"
fi

hdiutil verify "$OUT"
shasum -a 256 "$OUT"
if [[ -z "$PROFILE" ]]; then
  echo "WARNING: not notarized. Gatekeeper will block this DMG on other Macs." >&2
fi
