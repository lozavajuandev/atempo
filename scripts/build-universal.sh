#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export CLANG_MODULE_CACHE_PATH="$ROOT/build/cache/clang"
"$ROOT/scripts/build-app.sh"
# -disable-sandbox applies to compiler macro subprocesses in an already restricted workspace.
xcodebuild -project Atempo.xcodeproj -scheme Atempo -configuration Release \
    -derivedDataPath "$ROOT/build/universal" CODE_SIGNING_ALLOWED=NO \
    DEBUG_INFORMATION_FORMAT=dwarf OTHER_SWIFT_FLAGS=-disable-sandbox \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
ditto "$ROOT/build/universal/Build/Products/Release/Atempo.app" "$ROOT/dist/Atempo-universal.app"
if [ -f "$ROOT/dist/Atempo-universal.app/Contents/Resources/Atempo.icns" ]; then
    rm "$ROOT/dist/Atempo-universal.app/Contents/Resources/Atempo.icns"
fi
"$ROOT/scripts/sign-app.sh" "$ROOT/dist/Atempo-universal.app"
printf 'Built %s\n' "$ROOT/dist/Atempo-universal.app"
