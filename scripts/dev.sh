#!/bin/bash
# Build separate, disposable copies. Never replace the running personal app.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mode="${1:-both}"
case "$mode" in
    mac|iphone|both) ;;
    *) echo "Usage: ./scripts/dev.sh [mac|iphone|both]" >&2; exit 2 ;;
esac
out="$root/build/dev"
mkdir -p "$out"
stage="$(mktemp -d "$out/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
swift scripts/render-icon.swift "$out/Atempo.iconset"
python3 scripts/pack-icon.py "$out/Atempo.iconset" "$out/AtempoIcon.icns"

launch_dev() {
    local app="$1" executable="$2" pid
    mkdir -p "$app/Contents/Resources"
    cp "$out/AtempoIcon.icns" "$app/Contents/Resources/AtempoIcon.icns"
    plutil -replace CFBundleIconFile -string AtempoIcon.icns "$app/Contents/Info.plist"
    codesign --force --deep --sign - "$app"
    codesign --verify --deep --strict "$app"
    local target="$out/$(basename "$app")"
    # Restart only a development executable launched from this checkout.
    while read -r pid; do
        if [[ "$(ps -p "$pid" -o comm=)" == "$target/Contents/MacOS/$executable" ]]; then
            if [[ "${ATEMPO_DEV_BUILD_ONLY:-0}" == 1 ]]; then
                echo "Verified build, leaving running copy unchanged: $target"
                return
            fi
            kill -TERM "$pid"
        fi
    done < <(pgrep -x "$executable" || true)
    if [[ -e "$target" ]]; then mv "$target" "$stage/old-$executable.app"; fi
    mv "$app" "$target"
    echo "Built $target"
    if [[ "${ATEMPO_DEV_BUILD_ONLY:-0}" == 1 ]]; then return; fi
    open -n "$target" --args -AppleLanguages "(${ATEMPO_DEV_LANG:-es})"
}

if [[ "$mode" != iphone ]]; then
    args=(--disable-sandbox --configuration debug --scratch-path "$out/swift" -Xswiftc -DATEMPO_DEV)
    swift build "${args[@]}" --product Atempo
    bin="$(swift build "${args[@]}" --show-bin-path)"
    app="$stage/Sielio Focus Mac Dev.app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp Resources/Info.plist "$app/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string org.atempo.development.mac "$app/Contents/Info.plist"
    plutil -replace CFBundleExecutable -string AtempoMacDev "$app/Contents/Info.plist"
    for key in CFBundleName CFBundleDisplayName; do
        plutil -replace "$key" -string "Sielio Focus Mac Dev" "$app/Contents/Info.plist"
    done
    cp -f "$bin/Atempo" "$app/Contents/MacOS/AtempoMacDev"
    cp Resources/Olive.webp Resources/OliveBreeze.mp4 "$app/Contents/Resources/"
    launch_dev "$app" AtempoMacDev
fi

if [[ "$mode" != mac ]]; then
    if ! xcodebuild -project Mobile/AtempoMobile.xcodeproj -scheme AtempoDev -configuration Debug \
        -destination 'generic/platform=macOS,variant=Mac Catalyst' -derivedDataPath "$out/mobile" \
        ARCHS="$(uname -m)" CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO build >"$out/iphone.log" 2>&1; then
        tail -30 "$out/iphone.log" >&2
        exit 1
    fi
    app="$stage/Sielio Focus iPhone Dev.app"
    ditto "$out/mobile/Build/Products/Debug-maccatalyst/AtempoDev.app" "$app"
    launch_dev "$app" AtempoDev
fi
