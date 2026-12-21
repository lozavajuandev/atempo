#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [ "${ATEMPO_UNIVERSAL:-0}" = 1 ]; then
    "$ROOT/scripts/build-universal.sh"
    APP="$ROOT/dist/universal/Sielio Focus.app"
    ZIP="$ROOT/dist/Sielio-Focus-universal.zip"
else
    "$ROOT/scripts/build-app.sh"
    APP="$ROOT/dist/Sielio Focus.app"
    ZIP="$ROOT/dist/Sielio-Focus.zip"
fi
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
if [ -n "${ATEMPO_NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$ZIP" --keychain-profile "$ATEMPO_NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
fi
printf 'Packaged %s\n' "$ZIP"
