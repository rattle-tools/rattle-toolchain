# Compatibility matrix

| Toolchain | Upstream commit | Bazel | Compiler SHA-256 | Images | `setup-rattle` | VS Code extension |
|---|---|---|---|---|---|---|
| 0.1.0 | `3237c1496bb7566637d2bacf51c67d8c984d4e56` | 9.3.1 | `f33002fb...47e0` | `0.1.0` (one image: Bazel, source tree, root) | `v1` (default version 0.1.0) | 0.1.0 |
| 0.2.0 | same commit | 9.3.1 | same (the compiler is reused, not rebuilt) | `0.2.0-slim`, `0.2.0-full`, `0.2.0-dev`, `0.2.0` (= dev) | `v1` with `version: '0.2.0'` (needs the 1.1.0 release for `stdlib`) | 0.2.0 |

0.2.0 changes the packaging, not the compiler: same upstream commit, same compiler binary, same standard library sources.

## Platforms
| Platform | Status |
|---|---|
| Linux x86-64 with AVX2 | supported by upstream; tested here (Ubuntu 24.04 under WSL2, GitHub-hosted `ubuntu-24.04`) |
| Windows 11 with WSL2 and Docker Desktop | works (it is Linux x86-64 underneath); this is where the images were built and tested |
| macOS on Apple silicon, Linux on ARM | **not supported**: upstream targets x86-64 with AVX2 and the emulation fails with `Illegal instruction` |
| macOS on Intel, native Windows, other CPUs without AVX2 | not tested, not claimed |

## Compatible combinations that were tested
- `setup-rattle` 1.0.x with toolchain 0.1.0 and 0.2.0 archives (script tests, and the 0.1.0 consumer job on GitHub runners).
- The Jenkins, GitLab and Dev Container templates against the 0.1.0 image (see validation.md). Against the 0.2.0 images: see the release checklist in
  [releasing.md](releasing.md); the `full` image carries the Bazel configuration they rely on.
- 0.1.0 projects (Bazel with `bazel_dep(name = "rattle")`) build unchanged in the `dev` and `full` images: both ship `/etc/bazel.bazelrc` with the module override.
