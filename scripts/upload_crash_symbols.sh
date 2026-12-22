#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" != "--approved-qa" ]]; then
  echo "Usage: bash scripts/upload_crash_symbols.sh --approved-qa android QA_FIREBASE_APP_ID SPLIT_DEBUG_INFO_DIR" >&2
  echo "   or: bash scripts/upload_crash_symbols.sh --approved-qa ios GOOGLE_SERVICE_INFO_PLIST DSYM_DIR" >&2
  exit 2
fi
shift
[[ $# -eq 3 && -d "$3" ]] || exit 2
case "$1" in
  android)
    # Firebase CLI requires an authorized isolated project session.
    firebase crashlytics:symbols:upload --app="$2" "$3"
    ;;
  ios)
    [[ -f "$2" ]] || exit 2
    runner="ios/Pods/FirebaseCrashlytics/upload-symbols"
    [[ -x "$runner" ]] || exit 2
    "$runner" -gsp "$2" -p ios "$3"
    ;;
  *) exit 2 ;;
esac
