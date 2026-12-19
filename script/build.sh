#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for product in "SaberGlow" "SaberKeys"; do
  xcodebuild -quiet -project "SaberGlow.xcodeproj" -scheme "$product" \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$PWD/build" build
  codesign --verify --strict --verbose=2 "build/Build/Products/Release/$product.app"
done
