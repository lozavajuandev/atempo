#!/bin/bash
# Validate all targets against the device SDK even without a simulator or signing team.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p build/ios
flags=(-sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios17.0 -parse-as-library)
xcrun swiftc "${flags[@]}" -emit-module -module-name AtempoCore -emit-module-path build/ios/AtempoCore.swiftmodule Sources/AtempoCore/*.swift
xcrun swiftc "${flags[@]}" -typecheck -I build/ios Mobile/App/*.swift Sources/Atempo/{AccountCredentials,AccountView,DayView,DeviceAccount,Appearance,BreathScene,MountainArt,RhythmSetup}.swift
xcrun swiftc "${flags[@]}" -D ATEMPO_DEV -typecheck -I build/ios Mobile/App/*.swift Sources/Atempo/{AccountCredentials,AccountView,DayView,DeviceAccount,Appearance,BreathScene,MountainArt,RhythmSetup}.swift
for target in Monitor Report; do
    xcrun swiftc "${flags[@]}" -application-extension -typecheck Mobile/"$target"/*.swift
done
