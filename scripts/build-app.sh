#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export CLANG_MODULE_CACHE_PATH="$ROOT/build/cache/clang"
export SWIFT_MODULECACHE_PATH="$ROOT/build/cache/swift"
CONFIGURATION="${CONFIGURATION:-release}"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFT_MODULECACHE_PATH" "$ROOT/dist"
swift build --disable-sandbox --configuration "$CONFIGURATION" -debug-info-format none --product Atempo --scratch-path "$ROOT/build/swift" --cache-path "$ROOT/build/cache/spm"
BIN="$(swift build --disable-sandbox --configuration "$CONFIGURATION" --show-bin-path --scratch-path "$ROOT/build/swift" --cache-path "$ROOT/build/cache/spm")"
APP="$ROOT/dist/Atempo.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Atempo" "$APP/Contents/MacOS/Atempo"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
swift "$ROOT/scripts/render-icon.swift" "$ROOT/build/Atempo.iconset"
python3 "$ROOT/scripts/pack-icon.py" "$ROOT/build/Atempo.iconset" "$ROOT/build/AtempoIcon.icns"
cp "$ROOT/build/AtempoIcon.icns" "$APP/Contents/Resources/AtempoIcon.icns"
if [ -f "$APP/Contents/Resources/Atempo.icns" ]; then
    rm "$APP/Contents/Resources/Atempo.icns"
fi
cp "$ROOT/Resources/Olive.webp" "$APP/Contents/Resources/Olive.webp"
cp "$ROOT/Resources/OliveBreeze.mp4" "$APP/Contents/Resources/OliveBreeze.mp4"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
if [ -n "${ATEMPO_SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --entitlements "$ROOT/Resources/Atempo.entitlements" --sign "$ATEMPO_SIGN_IDENTITY" "$APP"
else
    codesign --force --sign - --entitlements "$ROOT/Resources/Atempo.entitlements" "$APP"
fi
codesign --verify --strict "$APP"
printf 'Built %s\n' "$APP"
