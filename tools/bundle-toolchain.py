#!/usr/bin/env python3
"""Maintainers only. Run with Python 3.9+ from a clean, built Open Rattle checkout."""
import gzip
import hashlib
import io
import os
from pathlib import Path
import subprocess
import sys
import tarfile

REV = "87e28cb248b464167978c136681bb7fb07b39389"
COMPILER = "16d5a361a7f810e17f0721000194fa2f66f288479f0808a7543cf48a00d3cee6"
root = Path.cwd()
output = Path(sys.argv[1]).resolve()
if subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() != REV:
    sys.exit("Wrong Open Rattle revision")
subprocess.run(["git", "diff", "--exit-code", "HEAD", "--quiet"], check=True)
if hashlib.sha256(Path("build/rattle").read_bytes()).hexdigest() != COMPILER:
    sys.exit("Unexpected compiler")
for binary in ("build/rattle", "build/libantt_facade.dylib"):
    subprocess.run(["codesign", "--verify", "--strict", binary], check=True)

# Collect the same logic inputs as --prove, including the generated call table.
bootstrap = Path("rattle/bootstrap/macos")
sys.path.insert(0, str(bootstrap))
import prove_macos
import prepare_std

files = {}
for path in ("build/rattle", "build/libantt_facade.dylib", "rattle/bazel/BUILD.bazel"):
    files[path] = Path(path)
for tool in ("prepare_std.py", "prove_macos.py", "generate_sources.py"):
    files[str(bootstrap / tool)] = bootstrap / tool
inputs = [p for _, p in prove_macos.collect_logic_libraries()]
inputs.extend(root / "rattle/library" / crate / "src"
              for crate in ("core", "os", "access", "heap", "global", "alloc", "std"))
for directory in inputs:
    for parent, _, names in os.walk(directory, followlinks=True):
        for name in names:
            path = Path(parent) / name
            path.resolve(strict=True).relative_to(root)
            files[str(path.relative_to(root))] = path

# The upstream key includes the compiler, sources and prepare_std.py itself.
cache = prepare_std.prepare(root / "build/rattle", root / "build/arm64-library")
for crate in prepare_std.CRATES:
    for ext in ("rti", "rtc", "rtb"):
        path = cache / f"{crate}.{ext}"
        files[str(path.relative_to(root))] = path

# Keep upstream notices and the licenses of the crates linked into the facade.
for name in subprocess.check_output(["git", "ls-files"], text=True).splitlines():
    path = Path(name)
    if path.name.upper().startswith(("LICENSE", "LICENCE", "NOTICE", "COPYRIGHT", "COPYING")):
        if path.is_file():
            files[name] = path
registry = Path(os.environ.get("CARGO_HOME", Path.home() / ".cargo")) / "registry/src"
tree = subprocess.check_output([
    "cargo", "tree", "--offline", "--locked", "--prefix", "none",
    "--manifest-path", "../build/macos-facade-dylib/Cargo.toml"
], cwd="antt", text=True)
for line in set(tree.splitlines()):
    name, version, *_ = line.split()
    if name.startswith("antt-"):
        continue
    crate = name + "-" + version[1:]
    licenses = list(registry.glob("*/" + crate + "/LICENSE*"))
    if not licenses:
        sys.exit("Missing license for " + crate)
    for path in licenses:
        files[f"licenses/{crate}/{path.name}"] = path
rust = Path(subprocess.check_output(["rustc", "--print", "sysroot"], cwd="antt",
                                    text=True).strip()) / "share/doc/rust"
for path in [rust / "COPYRIGHT-library.html", *(rust / "licenses").iterdir()]:
    files["licenses/rust/" + path.name] = path

# Materialize source links. No ownership data, absolute paths or links in the archive.
with output.open("xb") as raw, gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0) as gz:
    with tarfile.open(fileobj=gz, mode="w|") as tar:
        for name, path in sorted(files.items()):
            data = path.read_bytes()
            if name.startswith("build/") and (b"/Users/" in data or bytes(root) in data):
                sys.exit("Rebuild with --remap-path-prefix before packaging")
            info = tarfile.TarInfo(name)
            info.size = len(data)
            info.mode = 0o755 if name in ("build/rattle", "build/libantt_facade.dylib") else 0o644
            tar.addfile(info, io.BytesIO(data))
print(hashlib.sha256(output.read_bytes()).hexdigest(), output.name)
