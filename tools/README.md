# Packaging Open Rattle for Apple Silicon

This is the maintainer procedure for the RattleKit toolchain release. App developers can run [the quick start](../README.md#run-the-counter) instead.

1. Start from a clean [Open Rattle checkout](https://github.com/openrattleorg/rattle/tree/87e28cb248b464167978c136681bb7fb07b39389). Follow its [macOS bootstrap instructions](https://github.com/openrattleorg/rattle/blob/87e28cb248b464167978c136681bb7fb07b39389/rattle/bootstrap/macos/README.md) with the pinned Rust toolchain. Set `RUSTFLAGS` before building the facade to remap local source and Cargo paths. For example, use `--remap-path-prefix=$PWD=/open-rattle` with an absolute checkout path.
2. Use the compiler that reproduces the pinned SHA-256. The first release uses the compiler from [the upstream cross build](https://github.com/openrattleorg/rattle/actions/runs/51556423059), compared byte for byte with a native rebuild. The archive contains the rebuilt AnTT facade. Both binaries have ad hoc signatures. Keep the generated Cargo workspace in `build/macos-facade-dylib` for its dependency licenses.
3. Run the packager from the Open Rattle checkout. It selects the inputs for `bin/build` and `--prove`, materializes linked files, includes notices and caches the standard library. Use an output path outside the checkout.

```sh
python3 -B "$RATTLEKIT/tools/bundle-toolchain.py" ../open-rattle-macos-arm64.tar.gz
```

4. Set a fresh release version and the archive digest in [bin/setup](../bin/setup). Never replace an existing asset. From RattleKit run `tests/quickstart.sh /absolute/path/to/open-rattle-macos-arm64.tar.gz`. Also exercise `bin/test` and the OrbitPost proof against the extracted toolchain. Publish the asset and checksum under the matching tag, then repeat the quick start with an empty home directory.

The packaged subset supports RattleKit builds. Use a full upstream checkout to rebuild the compiler, run upstream self-tests or modify the toolchain.
