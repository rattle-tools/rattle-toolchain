# Architecture

```
upstream (pinned commit) --bootstrap (4-6 h, once)--> build/rattle (static, 107 MB)
        |                                                 |
        +----------- scripts/package-toolchain.sh --------+--> rattle-<v>-linux-x86_64.tar.gz
                                                                |        |        |
                                      GitHub Release -----------+        |        +--> Dockerfile -> GHCR + Docker Hub
                                      setup-rattle (download+verify)     |
                                                                          +--> GitLab / Dev Container (use the image)
```

- **Compiler**: statically linked x86-64 ELF; upstream's stage 4 and 5 builds were byte-identical.
  It links AnTT and musl and is not itself verified.
- **Module root**: upstream `rattle/` is a Bazel module. Rules (`rattle_binary`, `rattle_library`)
  run the compiler; building a crate checks its proofs. The `//bazel:rattle` flag defaults to
  `//:bootstrapped`, which copies `rattle/build/rattle`, so the archive places the compiler there.
- **AnTT**: Bazel builds AnTT's Rust crates from source (hermetic Rust toolchain downloaded by
  Bazel), so `antt/crates` and `antt/kernels` ship in the archive.
- **Consumers**: depend on `bazel_dep(name = "rattle")`, resolved by `--override_module`.
- **Excluded from archive**: upstream tests, examples, Mathlib port (393 MB), docs of AnTT.
- **Images**: 0.1.0 is the legacy full-tree image; later versions are built from the archive.
- **Platform**: linux/amd64 only, AVX2.
