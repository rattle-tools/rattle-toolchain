# rattle-toolchain

Unofficial, community-maintained binary distribution of the [Rattle](https://github.com/anthropics/rattle)
toolchain, so you can use Rattle without the 4-6 hour compiler bootstrap. It is independent of,
and not endorsed by, Anthropic. Upstream describes Rattle as a research preview, not security
audited, and not for production use or untrusted code. The same caveats apply here.

This repository contains packaging scripts, a Dockerfile, CI, examples and documentation. It does
not contain compiler binaries or upstream sources; those are fetched or built into release assets.

Pinned upstream: `anthropics/rattle@3237c1496bb7566637d2bacf51c67d8c984d4e56`, Bazel 9.3.1.

## Requirements

Linux x86-64 with AVX2 (Windows via WSL2 works), 16 GiB RAM recommended, network access.
Other OSes and CPU architectures are not supported by upstream.

## Quick start (Docker)

```sh
docker run --rm -it -v "$PWD":/workspace ghcr.io/rattle-tools/rattle:0.1.0
# or
docker run --rm -it -v "$PWD":/workspace istra23/rattle:0.1.0
```

Both registries serve the same image digest and need no authentication. Inside the 0.1.0 image the
toolchain is at `/opt/rattle/rattle`; add this once so your project can depend on it:

```sh
echo "common --override_module=rattle=/opt/rattle/rattle" >> ~/.bazelrc
```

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
package jobs using the public Docker image. See [docs/ci-cd.md](docs/ci-cd.md).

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

`scripts/fetch-upstream.sh && scripts/bootstrap.sh` wraps upstream's `bootstrap.sh` (4-6 hours,
32 GiB RAM). Upstream guarantees its own stage 4 and stage 5 builds are byte-identical; we have
not verified that an independent host reproduces our exact `rattle` checksum. Packaging an
archive from a given compiler is deterministic (`scripts/package-toolchain.sh`).

## Status

Tested (this repository's tests, Ubuntu 24.04 container on WSL2, 16 cores):

- clean-room install of the archive, hello-world build and run, positive and negative proof tests;
- the same tests and the GitLab template jobs (locally emulated) against the published 0.1.0 image;
- GHCR and Docker Hub 0.1.0 digests are identical.

Not yet run on real infrastructure: the GitHub workflows, `setup-rattle` on a GitHub runner,
a GitLab pipeline, a VS Code Dev Container session.

## Security limitations

See [SECURITY.md](SECURITY.md). Notably: the `rattle` binary is not formally verified; proofs end at
an unproved model of x86/Linux; untrusted code and shared caches are out of scope.

## License and attribution

Apache-2.0 for this repository. Rattle and AnTT are Copyright 2026 Anthropic PBC, Apache-2.0,
with third-party components under their own licenses; all notices are preserved in archives and
images. See [NOTICE](NOTICE).
