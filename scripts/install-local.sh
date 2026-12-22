#!/bin/bash
# Replace the personal copy in ~/Applications with a fresh build. History and settings live elsewhere and stay put.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
./scripts/build-app.sh
target="$HOME/Applications/Sielio Focus.app"
id=org.atempo.Atempo
mkdir -p "$HOME/Applications" build/previous
stage="$(mktemp -d "$HOME/Applications/.sielio-focus.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
ditto "dist/Sielio Focus.app" "$stage/new.app"
codesign --verify --deep --strict "$stage/new.app"

running() { pgrep -f "^$target/Contents/MacOS/Atempo" >/dev/null; }
# A normal quit pauses the timer and saves it. Never force it.
if running; then
    # NSRunningApplication needs no Automation permission, so this also works over SSH.
    osascript -l JavaScript -e "ObjC.import('AppKit'); \$.NSRunningApplication.runningApplicationsWithBundleIdentifier('$id').js.forEach(app => app.terminate)" >/dev/null
    for _ in {1..40}; do running || break; sleep 0.25; done
    if running; then echo "Sielio Focus did not quit. Nothing was replaced." >&2; exit 1; fi
fi
if [[ -e "$target" ]]; then mv "$target" "build/previous/Sielio Focus $(date +%Y%m%d-%H%M%S).app"; fi
mv "$stage/new.app" "$target"
open "$target"
echo "Installed $target"
