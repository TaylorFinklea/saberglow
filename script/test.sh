#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
script/build.sh
swiftc -D REMAPPER Shared/{Style,Overlay,Reader,Controller}.swift Full/KeyRemapper.swift Tests/main.swift -o build/checks
build/checks
for product in "SaberGlow" "SaberKeys"; do
  app="build/Build/Products/Release/$product.app"
  codesign --verify --strict "$app"
  binary="$app/Contents/MacOS/$product"
  plist="$app/Contents/Info.plist"
  [[ "$(plutil -extract CFBundleIdentifier raw "$plist")" == "io.taylorfinklea.$product" ]]
  [[ "$(plutil -extract CFBundleName raw "$plist")" == "$product" ]]
  [[ "$(plutil -extract CFBundleIconFile raw "$plist")" == "$product.icns" ]]
  cmp "Icons/$product.icns" "$app/Contents/Resources/$product.icns"
  [[ "$(find "$app/Contents/Resources" -name '*.icns' | wc -l)" -eq 1 ]]
  minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
  linked=$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" { print $2 }')
  if [[ "$minimum" != 27.3 || "$linked" != 27.3 ]]; then
    echo "$product requires macOS 27.3. Found Info.plist $minimum, executable $linked" >&2
    exit 1
  fi
  if LC_ALL=C grep -aEq '/Users/|/var/folders/|/private/tmp/' "$binary"; then
    echo "$product contains local build paths" >&2
    exit 1
  fi
  nm -u "$binary" > "build/$product.imports"
  if grep -E 'URLSession|NSURLConnection|_nw_|_CF(Read|Write)?Stream|_CFSocket|_getaddrinfo|SCStream|CGWindowListCreateImage|CGDisplayStream|_connect$' "build/$product.imports"; then exit 1; fi
  if [[ "$product" == "SaberGlow" ]]; then
    if grep -E 'CGEvent|IOHID' "build/$product.imports"; then exit 1; fi
    if LC_ALL=C grep -aEq 'add(Global|Local)MonitorForEventsMatchingMask:handler:' "$binary"; then
      echo "Unexpected keyboard monitor in $product" >&2
      exit 1
    fi
  else
    grep -q CGEventTapCreateForPid "build/$product.imports"
  fi
  echo "$product signature and imports passed"
done
