#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcrun clang -arch arm64 -mmacosx-version-min=15.0 -fobjc-arc -fblocks -Wall -Werror \
  tests/markup.m native/services.m -framework AppKit -framework ScreenCaptureKit -framework Vision \
  -framework CoreImage -framework CoreML -framework ImageIO -framework QuartzCore -o build/markup
out=$(mktemp -d "$PWD/build/preview.XXXXXX")
trap 'rm -rf "$out"' EXIT
if [[ ${RK_CAPTURE_TEST:-0} == 1 ]]; then
  build/markup "$PWD/build/probe.png" "$out/edited.png" "$out/pin.png"
else
  build/markup "$PWD/build/probe.png" "$out/edited.png"
fi
tests/ocr.sh "$PWD/build/probe.png"
bin/build tests/tools.rt build/tools
cat >build/tools.json <<'JSON'
{
  "name": "WindowProbe", "bundle_id":"local.rattlekit.windows", "version":"1.0","build":"1",
  "category":"public.app-category.utilities","files":[],"executable":"tools",
  "icon":"icon.png","resources":["probe.png"]
}
JSON
bin/package build/tools.json local
build/build/local/WindowProbe.app/Contents/MacOS/WindowProbe
