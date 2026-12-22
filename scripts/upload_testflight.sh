#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" != "--approved-upload" || $# -ne 2 || ! -f "$2" || "$2" != *.ipa ]]; then
  echo "Usage: bash scripts/upload_testflight.sh --approved-upload /path/to/signed.ipa" >&2
  exit 2
fi
: "${APP_STORE_CONNECT_KEY_ID:?App Store Connect API key ID required}"
: "${APP_STORE_CONNECT_ISSUER_ID:?App Store Connect issuer ID required}"
plist=$(mktemp)
trap 'rm -f "$plist"' EXIT
unzip -p "$2" Payload/Runner.app/Info.plist > "$plist"
admob=$(/usr/libexec/PlistBuddy -c 'Print GADApplicationIdentifier' "$plist")
if [[ ! "$admob" =~ ^ca-app-pub-[0-9]{16}~[0-9]{10}$ || "$admob" == ca-app-pub-3940256099942544~* ]]; then
  echo 'TestFlight requires the approved AdMob app ID. Sample IDs are QA only.' >&2
  exit 2
fi
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist")" = com.mflip.game
xcrun altool --upload-app --type ios --file "$2" \
  --apiKey "$APP_STORE_CONNECT_KEY_ID" --apiIssuer "$APP_STORE_CONNECT_ISSUER_ID"
