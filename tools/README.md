# Building the Open Rattle toolchain

Run these commands from the RattleKit checkout on Apple Silicon, macOS 15 or later. Use Apple Command Line Tools, Python 3.9+ and [rustup](https://rustup.rs/). The upstream Rust toolchain file selects `nightly-2026-08-15`. Allow network access for Git, Rust and Cargo during the first build.

```sh
unset OPEN_RATTLE_ROOT
bin/setup --from-source -j 4
bin/verify
tests/quickstart.sh
bin/test
```

[Setup](../bin/setup) follows the [pinned upstream bootstrap](https://github.com/openrattleorg/rattle/blob/87e28cb248b464167978c136681bb7fb07b39389/rattle/bootstrap/macos/README.md#building-from-scratch-on-apple-silicon-macos). It checks the Git revision, builds AnTT using its lockfile, generates mounts and compiler sources, and runs the stage 0 interpreter to produce stage 1. Self-hosting builds stages 2–4 and the native AnTT facade. The install requires identical stage 3 and 4 executables and valid local signatures. Agreement checks reproducibility within this bootstrap. The upstream source, build tools and OS remain trusted.

Setup writes progress to stderr and the resulting checkout path to stdout. The default cache is `~/.local/share/rattlekit/source-<revision>`. The first run may take hours. Use a lower job count on memory-constrained machines. A failed build leaves the previous installation alone.

### Stage 0 compatibility

At this pin the macOS Python driver passes too few arguments to `import_crate` when naming a large crate like `core`. [The compatibility patch](macos-stage0.patch) follows [the same revision’s reference driver](https://github.com/openrattleorg/rattle/blob/87e28cb248b464167978c136681bb7fb07b39389/rattle/reference/stage0/stage0.sh#L136-L146). It resolves imports one round at a time and passes the rounds into `import_crate`. Setup applies it only for the AnTT bootstrap and reverses it before self-hosting. The compiler sources and proof rules stay unchanged.

## Explicit alternatives

For an offline start, run `root=$(bin/setup --quick) && export OPEN_RATTLE_ROOT="$root"`. This checks the compiler SHA-256 and prints the selected path. It searches local source builds first, then `~/.local/share/open-rattle` and the previous `~/.local/share/rattlekit/open-rattle-87e28cb24-1` cache. Only use this if you trust those installations, including the scripts, facade and proof cache. A digest check on the executable alone cannot establish their provenance.

- Point `OPEN_RATTLE_ROOT` at your own built checkout of the pinned revision to skip setup. The kit uses its compiler, proof driver, logic cache and libraries. Use only a checkout you trust.
- To supply the first compiler yourself, run `root=$(bin/setup --seed /absolute/path/to/build/rattle) && export OPEN_RATTLE_ROOT="$root"`. This trusts the seed and its dependencies. The seeded build has its own cache at `source-<revision>-seeded`. A second seeded invocation reuses that cache for this revision.
- Unset `OPEN_RATTLE_ROOT` for the default path. The `--from-source` flag ignores the override and reuses only the default source build.

To inspect the verification boundary, compare the [contracts](../verified/src) with the [build script](../bin/build). Run [the geometry tests](../tests/geometry.sh) and [the frame-rate regression](../tests/verification.sh) to see the prover reject deliberately broken copies. These tests leave the original sources untouched.
