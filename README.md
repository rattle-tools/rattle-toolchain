# rattle-toolchain

Unofficial, community-maintained binary distribution of the [Rattle](https://github.com/anthropics/rattle)
toolchain, so you can use Rattle without the 4-6 hour compiler bootstrap. It is independent of,
and not endorsed by, Anthropic. Upstream describes Rattle as a research preview, not security
audited, and not for production use or untrusted code. The same caveats apply here.

This repository contains packaging scripts, a multi-stage Dockerfile, the command-line wrappers, CI, examples and documentation. It does
not contain compiler binaries or upstream sources; those are fetched or built into release assets.

Pinned upstream: `anthropics/rattle@3237c1496bb7566637d2bacf51c67d8c984d4e56`, Bazel 9.3.1. Current release: **0.2.0** (see [CHANGELOG.md](CHANGELOG.md) and [docs/compatibility.md](docs/compatibility.md)).

## Requirements

Linux x86-64 with AVX2 (Windows via WSL2 works), 16 GiB RAM recommended, network access.
Other OSes and CPU architectures are not supported by upstream.

## Quick start (Docker)

Three image variants (details in [docs/images.md](docs/images.md)):

| | slim | full | dev |
|---|---|---|---|
| Compile and run | yes, fast | yes | yes |
| Proof verification | **no** | **yes, on by default, works offline** | yes (cold cache) |
| Bazel, source tree | no | Bazel | Bazel and the upstream tree |
| Runs as | non-root | non-root | root (like 0.1.0) |

```sh
printf 'fn main() {\n    println!("Hello from Rattle!");\n}\n' > hello.rs

# compile and run, no proofs (slim says so on every run)
docker run --rm -v "$PWD":/src ghcr.io/rattle-tools/rattle:slim rattle-run hello.rs

# verify proofs, then run (full: proofs are on; the standard library's proofs are baked in)
docker run --rm -v "$PWD":/src ghcr.io/rattle-tools/rattle:full rattle-run --proved hello.rs

# a development shell with Bazel and the upstream source (also what `latest` and the bare `0.2.0` tag are)
docker run --rm -it -v "$PWD":/src -w /src ghcr.io/rattle-tools/rattle:dev
```

The same images are on Docker Hub as `istra23/rattle`. **Compiling is not verifying:** unproved builds check syntax and types only, and the tools
say so. See [docs/cli.md](docs/cli.md) for `rattle-run`, `rattle-build`, `rattle-check`. Upgrading from 0.1.0: [docs/migration-0.1.0-to-0.2.0.md](docs/migration-0.1.0-to-0.2.0.md)
(the 0.1.0 image is unchanged and still published).

## A standalone project

`examples/hello-world` is a minimal Rattle project:

```starlark
# MODULE.bazel
bazel_dep(name = "rattle")
# BUILD.bazel
load("@rattle//bazel:rules.bzl", "rattle_binary")
rattle_binary(name = "hello", deps = ["@rattle//library/std"])
```

```sh
cd examples/hello-world && bazel build //... && bazel-bin/hello   # Hello from Rattle
```

The first build checks the standard library and logic (about 3 minutes on 16 cores, more on fewer).

## Formal verification example

`examples/formal-verification` holds two crates that differ by one line:

- `//verified`: `add(x, y)` has `requires { x + y < 256 }`; the build succeeds, which means every
  proof obligation, including the overflow check on `x + y`, was discharged.
- `//rejected`: same function without the precondition. The build fails with
  `goal overflow_add-result ... (args.x + args.y) < (2 ^ 8)` and the counterexample `255 + 1`.

```sh
cd examples/formal-verification
bazel build //verified    # succeeds
bazel build //rejected    # must fail
```

Proofs are never skipped in these tests. (Upstream's `rattle build --unproved` exists; we do not use it.)

## GitHub Actions

```yaml
steps:
  - uses: actions/checkout@v4
  - uses: rattle-tools/setup-rattle@v1
    with:
      version: '0.1.0'
  - run: bazel build //...
```

See https://github.com/rattle-tools/setup-rattle. Status: see "Status" below.

## GitLab CI

Include `integrations/gitlab/rattle.gitlab-ci.yml`; it provides compile, verify, test and optional
package jobs using the public Docker image. A declarative `integrations/jenkins/Jenkinsfile` is also
provided. See [docs/ci-cd.md](docs/ci-cd.md).

## VS Code Dev Container

Open the repository in VS Code and run "Dev Containers: Reopen in Container". The configuration in
`.devcontainer/` uses the GHCR image.

## Toolchain archive

`rattle-<version>-linux-x86_64.tar.gz` (GitHub Releases) contains the compiler, the module root
(`rattle/`: Bazel rules, standard library, logic), AnTT libraries and sources Bazel needs, the x86
model, `SHA256SUMS`, `TOOLCHAIN.json` (upstream commit, Bazel version, compiler checksum), upstream
LICENSE/NOTICE and third-party notices. See [docs/installation.md](docs/installation.md).

## Architecture and compatibility

See [docs/architecture.md](docs/architecture.md).

| Toolchain | Upstream commit | Bazel | Platform |
|---|---|---|---|
| 0.1.0 | 3237c14 | 9.3.1 | linux/amd64, AVX2 |

## Reproducing the compiler

`scripts/fetch-upstream.sh && scripts/bootstrap.sh` wraps upstream's `bootstrap.sh` (4 to 6 hours,
32 GiB RAM recommended upstream; others report 3 hours with less in a container, see the issue below).
Upstream guarantees its own stage 4 and stage 5 builds are byte-identical, and ours were. Packaging an
archive from a given compiler is deterministic (`scripts/package-toolchain.sh`).

Our compiler's SHA-256 is `f33002fb...47e0` (full value in `upstream.lock`). Comments in
[anthropics/rattle#13](https://github.com/anthropics/rattle/issues/13) report several independent
bootstraps of the same commit producing this same hash. We have not verified those reports ourselves
and have not re-bootstrapped on another host.

## Related community projects

Others published prebuilt Rattle binaries and tooling for the same upstream commit before this
repository existed; see the thread above. Examples:
[Decryptu/rattle-prebuilt](https://github.com/Decryptu/rattle-prebuilt),
[CS21B043/rattle-bench](https://github.com/CS21B043/rattle-bench) and
[CS21B043/setup-rattle](https://github.com/CS21B043/setup-rattle) (a different GitHub Action with
the same name, which also caches proofs),
[pete-builds/rattle-workshop](https://github.com/pete-builds/rattle-workshop) (container build notes).
This project is not the first, and it does not replace them. What it adds is the packaging described
above (complete toolchain archive, images on two registries, CI templates, extension, tests).

## Status

The full record, with commands, environments and findings, is in [docs/validation.md](docs/validation.md).
In short, tested: installation from the release archive without Docker; anonymous pulls from GHCR
and Docker Hub with positive and negative proof tests; `setup-rattle@v1` from an independent
repository on GitHub runners; this repository's CI; the Dev Container config with the `devcontainer` CLI; the Jenkinsfile on a local Jenkins controller.

Not run on real infrastructure: a GitLab pipeline (template commands were run locally), the VS Code
Dev Containers UI (the config was run with the `devcontainer` CLI), Jenkins in production, platforms other than Linux x86-64 with AVX2.

## Security limitations

See [SECURITY.md](SECURITY.md). Notably: the `rattle` binary is not formally verified; proofs end at
an unproved model of x86/Linux; untrusted code and shared caches are out of scope.

## License and attribution

Apache-2.0 for this repository. Rattle and AnTT are Copyright 2026 Anthropic PBC, Apache-2.0,
with third-party components under their own licenses; all notices are preserved in archives and
images. See [NOTICE](NOTICE).
