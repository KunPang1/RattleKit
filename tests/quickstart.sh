#!/bin/bash
# Pass a release archive to exercise a clean first install without the network.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
unset OPEN_RATTLE_ROOT RATTLEKIT
export HOME="$temp/First Mac" PATH="$temp/bin:$PATH"
mkdir "$HOME" "$temp/bin"
export RK_TEST_FILE="$temp/bad-archive"
printf invalid > "$RK_TEST_FILE"
cat > "$temp/bin/curl" <<'CURL'
#!/bin/bash
set -eu
while [[ $1 != --output ]]; do shift; done
cp "$RK_TEST_FILE" "$2"
CURL
cat > "$temp/bin/open" <<'OPEN'
#!/bin/bash
set -eu
[[ "$1" == -n && -d "$2" ]]
codesign --verify --deep --strict "$2"
echo "$2" > "$HOME/launch"
OPEN
chmod +x "$temp/bin/"*
if "$root/bin/setup" > "$temp/log" 2>&1; then exit 1; fi
grep -F 'checksum mismatch' "$temp/log"
if OPEN_RATTLE_ROOT="$temp/missing" "$root/bin/setup" > "$temp/log" 2>&1; then exit 1; fi
grep -F "$temp/missing/build/rattle" "$temp/log"
if "$root/bin/build" > "$temp/log" 2>&1; then exit 1; fi
grep -F 'Usage:' "$temp/log"
if [[ $# == 0 ]]; then
  echo "Setup error paths passed. Pass the release archive to test installation and launch."
  exit 0
fi
RK_TEST_FILE=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$HOME"
"$root/bin/new" FirstApp
test "$(cat launch)" = "$PWD/FirstApp/build/FirstApp.app"
grep -F 'Window::new("FirstApp"' FirstApp/src/main.rt
echo '// Keep this edit' >> FirstApp/src/main.rt
if "$root/bin/new" FirstApp; then exit 1; fi
grep -F 'Keep this edit' FirstApp/src/main.rt
# Fail any further download, including on an offline rebuild.
unset RK_TEST_FILE
cache=$("$root/bin/setup")
test "$cache" = "$(OPEN_RATTLE_ROOT="$cache" "$root/bin/setup")"
test -s "$cache/build/arm64-library/"*/std.rtb
test "$(find "$cache/build/arm64-library" -mindepth 1 -maxdepth 1 -type d | wc -l)" -eq 1
ln -s "$cache" "$HOME/.local/share/open-rattle"
test "$cache" = "$("$root/bin/setup")"
FirstApp/run
echo 'Quick start passed'
