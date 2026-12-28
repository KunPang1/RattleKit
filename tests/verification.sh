#!/bin/bash
# Violate a contract at a rate the executable smoke cases never use.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
OPEN_RATTLE_ROOT=$(bin/setup)
export OPEN_RATTLE_ROOT
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cp bin/{build,setup} "$tmp/bin/"
cp -R verified "$tmp/"
sed 's/if rate == 0 { 1 }/if rate == 0 || rate == 119 { 1 }/' verified/src/main.rt > "$tmp/verified/src/main.rt"
if "$tmp/bin/build" examples/hello/src/main.rt "$tmp/hello" > "$tmp/log" 2>&1; then
  echo "A broken frame-rate contract passed" >&2
  exit 1
fi
if ! grep -Fq 'frame_rate-returns-clause-common' "$tmp/log"; then
  cat "$tmp/log" >&2
  exit 1
fi
echo 'Prover rejected the 119 FPS regression before GUI compilation'
test ! -e "$tmp/hello"
