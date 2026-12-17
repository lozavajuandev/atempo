#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export CLANG_MODULE_CACHE_PATH="$ROOT/build/cache/clang"
export SWIFT_MODULECACHE_PATH="$ROOT/build/cache/swift"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFT_MODULECACHE_PATH"
swift test --disable-sandbox --scratch-path "$ROOT/build/swift" --cache-path "$ROOT/build/cache/spm"
