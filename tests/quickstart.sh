#!/bin/bash
# Exercise setup selection, scaffolding and offline rebuilds without launching a GUI.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
built=$("$root/bin/setup")
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
unset OPEN_RATTLE_ROOT RATTLEKIT
export HOME="$temp/First Mac" PATH="$temp/bin:$PATH"
mkdir -p "$HOME/.local/share" "$temp/bin"
if "$root/bin/setup" --quick > "$temp/log" 2>&1; then exit 1; fi
grep -F 'No matching local compiler' "$temp/log"
if (cd "$HOME" && "$root/bin/new" --quick Empty) > "$temp/log" 2>&1; then exit 1; fi
test ! -e "$HOME/Empty"
grep -F 'No matching local compiler' "$temp/log"
ln -s "$built" "$HOME/.local/share/open-rattle"
test "$("$root/bin/setup" --quick)" = "$built"
# A legacy install must never be silently trusted. Stop before any network I/O.
printf '#!/bin/bash\necho "attempted source fetch" >&2\nexit 1\n' > "$temp/bin/git"
printf '#!/bin/bash\nexit 1\n' > "$temp/bin/cargo"
cat > "$temp/bin/open" <<'OPEN'
#!/bin/bash
set -eu
[[ "$1" == -n && -d "$2" ]]
codesign --verify --deep --strict "$2"
echo "$2" > "$HOME/launch"
OPEN
chmod +x "$temp/bin/"*
if "$root/bin/setup" > "$temp/log" 2>&1; then exit 1; fi
grep -F 'attempted source fetch' "$temp/log"
if OPEN_RATTLE_ROOT="$built" "$root/bin/setup" --from-source > "$temp/log" 2>&1; then exit 1; fi
grep -F 'attempted source fetch' "$temp/log"
if "$root/bin/setup" --seed "$temp/missing" > "$temp/log" 2>&1; then exit 1; fi
grep -F 'Missing executable seed' "$temp/log"
if OPEN_RATTLE_ROOT="$temp/missing" "$root/bin/setup" > "$temp/log" 2>&1; then exit 1; fi
grep -F "$temp/missing/build/rattle" "$temp/log"
if "$root/bin/build" > "$temp/log" 2>&1; then exit 1; fi
grep -F 'Usage:' "$temp/log"
export OPEN_RATTLE_ROOT="$built"
test "$("$root/bin/setup")" = "$built"
cd "$HOME"
"$root/bin/new" FirstApp
test "$(cat launch)" = "$PWD/FirstApp/build/FirstApp.app"
grep -F 'Window::new("FirstApp"' FirstApp/src/main.rt
echo '// Keep this edit' >> FirstApp/src/main.rt
if "$root/bin/new" FirstApp; then exit 1; fi
grep -F 'Keep this edit' FirstApp/src/main.rt
test -s "$built/build/arm64-library/"*/std.rtb
FirstApp/run
unset OPEN_RATTLE_ROOT
"$root/bin/new" --quick CachedApp
test "$(cat launch)" = "$PWD/CachedApp/build/CachedApp.app"
CachedApp/run
echo 'Quick start passed'
