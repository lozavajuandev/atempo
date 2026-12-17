#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$1"
identity="${ATEMPO_SIGN_IDENTITY:--}"
args=(--force --sign "$identity")
if [[ "$identity" != "-" ]]; then
    args+=(--options runtime --timestamp)
    if [[ ! "${ATEMPO_TEAM_ID:-}" =~ ^[A-Z0-9]{10}$ ]]; then
        echo 'Set ATEMPO_TEAM_ID to the signing team for the shared timer.' >&2
        exit 1
    fi
fi
sign_bundle() {
    local entitlements="build/$1.entitlements"
    cp "Resources/$1.entitlements" "$entitlements"
    if [[ "$identity" == "-" ]]; then
        /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.application-groups' "$entitlements"
    else
        /usr/libexec/PlistBuddy -c "Set :com.apple.security.application-groups:0 $ATEMPO_TEAM_ID.org.atempo.shared" "$entitlements"
    fi
    codesign "${args[@]}" --entitlements "$entitlements" "$2"
}
sign_bundle Widget "$app/Contents/PlugIns/AtempoWidgets.appex"
sign_bundle Atempo "$app"
codesign --verify --deep --strict "$app"
