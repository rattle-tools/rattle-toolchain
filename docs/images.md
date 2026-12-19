# Image variants

Published as `ghcr.io/rattle-tools/rattle` and `docker.io/istra23/rattle` (same digests in both).

| | **slim** | **full** | **dev** |
|---|---|---|---|
| For | trying Rattle, fast unproved builds, CI that only needs a compiler | proof verification, CI, offline use | working on Rattle itself or on Bazel projects, Dev Containers |
| Compiler and prebuilt standard library | yes | yes | yes |
| Bazel | **no** | yes, pinned | yes, pinned |
| Proofs | **no** (`--proved` is an error) | yes, **on by default**, results of the standard library's proofs are baked in; works with `--network none` | yes, off by default; the cache starts empty |
| Upstream source tree | no | no | yes, at the pinned commit (`/opt/rattle`) |
| C toolchain | no | yes (Bazel needs one) | yes |
| Default user | `rattle` (uid 1000) | `ubuntu` (uid 1000) | **root** (as the 0.1.0 image was) |
| Base | alpine 3.21 | ubuntu 24.04 | ubuntu 24.04 |
| Working directory | `/src` | `/src` | `/opt/rattle/rattle` (compatible with 0.1.0; use `-w /src` for a mounted project) |
| Size | see [benchmarks.md](benchmarks.md) | see benchmarks.md | see benchmarks.md |

```sh
docker run --rm -v "$PWD":/src ghcr.io/rattle-tools/rattle:slim rattle-run hello.rs
docker run --rm -v "$PWD":/src ghcr.io/rattle-tools/rattle:full rattle-run --proved hello.rs
docker run --rm -it -v "$PWD":/src -w /src -v rattle-cache:/var/cache/rattle ghcr.io/rattle-tools/rattle:dev
```

## Tags
| Tag | Meaning | Moves? |
|---|---|---|
| `0.2.0-slim`, `0.2.0-full`, `0.2.0-dev` | one variant of one release | never |
| `0.2.0` | the **dev** variant of 0.2.0, the same layout as the 0.1.0 image | never |
| `slim`, `full`, `dev` | the newest release of that variant | forward only |
| `latest` | the newest **dev** variant, so that `latest` keeps meaning what it meant in 0.1.0 (Bazel, source tree, root) | forward only |
| `0.1.0` | the original image, untouched | never |

Versioned tags are never overwritten (the release workflow checks before it pushes). Floating tags only move to a newer version, and
`scripts/publish.sh` refuses to move them back.

## Requirements and notes
- Linux x86-64 with AVX2. Other platforms are not supported by upstream; Apple-silicon emulation fails with `Illegal instruction`.
- **Memory:** slim needs about 30 MB for a small program. Full and dev prove with Bazel; plan for **16 GB** on a machine that proves
  something upstream's cache does not already cover (a cold proof of the standard library measured about 17 GB).
- **Persistent cache (dev):** `-v rattle-cache:/var/cache/rattle` keeps Bazel's disk and repository caches between runs; `-v rattle-bazel:/root/.cache`
  keeps its output base.
- **Offline:** every variant builds unproved offline. Full also proves offline for programs whose dependencies are the standard library.
  A Bazel project with other dependencies still needs the network once.
- **Updates versus reproducibility:** the base images are pinned by digest, and the build then applies the distribution's security updates
  (`apk upgrade`, `apt-get upgrade`), because a vulnerability scan found fixable HIGH issues in the pinned base. The image content therefore depends on
  the build date; the compiler, standard library and archive are verified by SHA-256 regardless.

## Supply chain
Each release build verifies the archive and the compiler by SHA-256, the Bazel binary by SHA-256 and the upstream tree by commit; scans each image
with Trivy (fixable HIGH and CRITICAL fail the build); pushes with an SBOM and max-mode provenance attestation; and attaches the SPDX SBOMs and
provenance to the GitHub release. Third-party notices ship in `/opt/rattle/notices`. GitHub Actions are pinned by commit hash.

### What the vulnerability scan covers
Each image is scanned with Trivy (HIGH and CRITICAL with a fix available fail the build). Results for the 0.2.0 images built on 2026-12-19: slim, dev and full: **0** in the operating system packages and in
everything outside the baked Bazel cache. The `full` image's repository cache (`/opt/rattle/cache/repo`, the third-party sources Bazel fetched while proving the standard library) is **excluded from the gate** and scanned separately,
because it contains material that Rattle never runs: rules_rust's `crate_universe` test fixtures (`Cargo.lock` files of toy projects, with old versions of crates such as `openssl`, `surrealdb` or `smallvec`) and the Java tool jars bundled with Bazel's rules.
That scan reported 61 distinct HIGH/CRITICAL findings on the build date; the list is saved with each release (`trivy-bazel-cache-full.txt`) so it is not hidden. This is a judgement, not a proof of harmlessness: the cache cannot be pruned
(Bazel needs whole fetched repositories), and the `slim` image does not contain it. If you will run untrusted code or expose the image, prefer `slim`.
