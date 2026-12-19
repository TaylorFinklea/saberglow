#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
product="${1:-SaberGlow}"
case "$product" in
  'SaberGlow'|'SaberKeys') ;;
  *) echo "Expected SaberGlow or SaberKeys" >&2; exit 2 ;;
esac
script/build.sh
open "build/Build/Products/Release/$product.app"
