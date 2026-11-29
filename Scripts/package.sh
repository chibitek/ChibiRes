#!/bin/bash
# package.sh — Chibitek, 2026-11-29
# Build, sign, notarize, staple and verify ChibiRes as a .dmg.
# Notarization uses an App Store Connect API key from the environment:
#   APPLE_API_KEY (path to the .p8), APPLE_API_KEY_ID, APPLE_API_ISSUER.
#   SIGNING_IDENTITY = the Developer ID Application identity.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGNING_IDENTITY:?Set the approved Developer ID Application identity}"
: "${APPLE_API_KEY:?Set APPLE_API_KEY (path to the .p8)}"
: "${APPLE_API_KEY_ID:?Set APPLE_API_KEY_ID}"
: "${APPLE_API_ISSUER:?Set APPLE_API_ISSUER}"
case "$SIGNING_IDENTITY" in
  'Developer ID Application: '*) ;;
  *) echo 'A Developer ID Application signing identity is required.' >&2; exit 1 ;;
esac

mkdir -p build
xcodegen generate
xcodebuild -project ChibiRes.xcodeproj -scheme ChibiRes -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData \
  CODE_SIGN_IDENTITY="$SIGNING_IDENTITY" CODE_SIGN_STYLE=Manual \
  OTHER_CODE_SIGN_FLAGS='--timestamp' build > build/release-build.log 2>&1

app='build/DerivedData/Build/Products/Release/ChibiRes.app'
python3 scripts/check-signing.py "$app"

notary_key_args=(--key "$APPLE_API_KEY" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER")

# Notarize + staple the .app.
ditto -c -k --keepParent "$app" build/ChibiRes-notary.zip
xcrun notarytool submit build/ChibiRes-notary.zip "${notary_key_args[@]}" \
  --wait --output-format json > build/notarization-app.json
python3 - <<'PY'
import json
r = json.load(open('build/notarization-app.json'))
if r.get('status') != 'Accepted':
    raise SystemExit('Apple did not accept the app: ' + str(r.get('status')))
PY
xcrun stapler staple "$app"

# Build the .dmg from the stapled app, then notarize + staple it.
dmg='build/ChibiRes.dmg'
rm -f "$dmg"
hdiutil create -volname ChibiRes -srcfolder "$app" -ov -format UDZO "$dmg" > build/dmg.log 2>&1
xcrun notarytool submit "$dmg" "${notary_key_args[@]}" \
  --wait --output-format json > build/notarization-dmg.json
python3 - <<'PY'
import json
r = json.load(open('build/notarization-dmg.json'))
if r.get('status') != 'Accepted':
    raise SystemExit('Apple did not accept the dmg: ' + str(r.get('status')))
PY
xcrun stapler staple "$dmg"

# Verify.
xcrun stapler validate "$app"
xcrun stapler validate "$dmg"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose=2 "$app"
shasum -a 256 "$dmg" > "$dmg.sha256"
printf 'Signed and notarized dmg: %s\n' "$dmg"
