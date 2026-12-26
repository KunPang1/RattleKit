#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
xcrun clang -arch arm64 -mmacosx-version-min=15.0 -fobjc-arc -fblocks -Wall -Werror \
  tests/ocr.m native/services.m -framework AppKit -framework Vision -framework CoreML -framework ImageIO \
  -framework QuartzCore -o build/test-ocr
out=$(mktemp -d "$PWD/build/ocr-test.XXXXXX")
trap 'rm -rf "$out"' EXIT
build/test-ocr "$out" "$@"
