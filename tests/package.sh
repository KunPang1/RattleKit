#!/bin/bash
# Run after bin/test has generated build/probe.png.
set -euo pipefail
cd "$(dirname "$0")/.."
unset RK_APP_IDENTITY RK_INSTALLER_IDENTITY RK_PROFILE
bin/build tests/sandbox.rt build/SandboxProbe
sips -z 1024 1024 build/probe.png --out build/icon.png >/dev/null
cat > build/test-package.json <<'JSON'
{
  "name": "SandboxProbe", "bundle_id": "local.rattlekit.probe",
  "version": "1.0", "build": "1", "category": "public.app-category.utilities",
  "files": ["user-selected.read-write"], "executable": "SandboxProbe",
  "icon": "icon.png", "resources": ["probe.png"]
}
JSON
for mode in store testflight; do
  if bin/package build/test-package.json "$mode" >build/rejection.log 2>&1; then
    echo "Distribution packaging accepted missing identities" >&2
    exit 1
  fi
  grep -q 'RK_APP_IDENTITY' build/rejection.log
done
if RK_DEVELOPMENT_IDENTITY=missing bin/package build/test-package.json development >build/rejection.log 2>&1; then
  echo "Development packaging accepted a missing certificate"
  exit 1
fi
grep -q 'RK_DEVELOPMENT_IDENTITY' build/rejection.log
bin/package build/test-package.json local
fixture=$(mktemp /private/tmp/rattlekit.XXXXXX)
trap 'rm -f "$fixture"' EXIT
echo "Outside the container" > "$fixture"
build/build/local/SandboxProbe.app/Contents/MacOS/SandboxProbe "$fixture"
