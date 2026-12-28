#!/bin/bash
# Exercise the real bridge, then require proof failures at four distinct contracts.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
bin/build tests/geometry.rt "$tmp/geometry"
"$tmp/geometry"
mkdir "$tmp/bin"
cp bin/{build,setup,verify} "$tmp/bin/"
cp -R verified "$tmp/"
reject() {
  sed "$2" verified/src/geometry.rt > "$tmp/verified/src/geometry.rt"
  if "$tmp/bin/verify" > "$tmp/log" 2>&1 || ! grep -Fq "geometry-$1\` has goals" "$tmp/log"; then
    cat "$tmp/log" >&2
    echo "Expected the prover to reject $1" >&2
    exit 1
  fi
  echo "Prover rejected the $1 regression"
}
reject valid 's/length >= 64/length > 64/'
reject inside 's/p >= x/p > x/'
reject overlap 's/(x as i64) < extent(y, h)/(x as i64) <= extent(y, h)/'
reject local 's/p - origin as i64/p + origin as i64/'
reject clamp 's/length < low { low }/length < low { high }/'
