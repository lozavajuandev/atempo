#!/bin/bash
# The source distribution belongs to the app and can be used by any website.
set -euo pipefail
cd "$(dirname "$0")/.."
revision="$(git rev-parse --verify HEAD)"
mkdir -p dist
stage="$(mktemp -d dist/source.XXXXXX)"
trap 'rm -rf "$stage"' EXIT
git archive --format=zip --prefix=Sielio-Focus/ -o "$stage/Sielio-Focus-source.zip" "$revision" -- \
    Atempo.xcodeproj Package.swift Resources Sources Tests Mobile Sync scripts LICENSE \
    README.md CONTRIBUTING.md PRIVACY.md PRODUCT.md DESIGN.md CHANGELOG.md \
    BACKLOG.md RESEARCH.md ROADMAP.md AGENTS.md agent-harness .gitignore
unzip -tq "$stage/Sielio-Focus-source.zip"
mv "$stage/Sielio-Focus-source.zip" dist/Sielio-Focus-source.zip
printf 'Built dist/Sielio-Focus-source.zip for %s\n' "$revision"
