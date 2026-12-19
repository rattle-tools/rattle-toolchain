# Changelog

Format follows Keep a Changelog; versions follow the toolchain archive version.

## 0.2.0 - unreleased
Packaging release: same upstream commit (`3237c1496`), same compiler binary (SHA-256 `f33002fb...47e0`, reused, not rebuilt), same Bazel (9.3.1).
- Three image variants from one multi-stage Dockerfile: **slim** (compiler and prebuilt standard library, unproved only, no Bazel, non-root, about 68 MB compressed),
  **full** (proofs on by default, standard-library proofs baked into a content-addressed cache so proved builds run in seconds and offline, non-root), **dev** (Bazel, upstream source tree, root, persistent-cache ready).
  Tags: `X.Y.Z-slim|full|dev`, `slim|full|dev`, bare `X.Y.Z` and `latest` = dev (so `latest` keeps its 0.1.0 meaning). See docs/images.md.
- New commands `rattle-run`, `rattle-build`, `rattle-check` (also in the archive). Modes are explicit and announced; `--proved` in slim is an error; nothing falls back silently. See docs/cli.md.
- Supply chain: base images pinned by digest; Bazel, archive, compiler and upstream tree verified; Trivy scan of every image in CI and release (fixable HIGH/CRITICAL fail); SBOM and max provenance on release images; GitHub Actions pinned by commit hash (`scripts/pin-actions.sh`).
- Release workflow: dry-run mode; tests every variant before pushing; versioned tags immutable and floating tags forward-only (tested against a real registry); SBOMs attached to the release.
- Docs: images, CLI, compatibility matrix, migration guide, releasing, benchmarks.
- Not changed: the 0.1.0 images and archive; the legacy single-image Dockerfile is kept as docker/Dockerfile.archive-single-image.

## 0.1.0 - released; images published
- Upstream: anthropics/rattle at 3237c1496bb7566637d2bacf51c67d8c984d4e56, Bazel 9.3.1.
- Container images `ghcr.io/rattle-tools/rattle:0.1.0` and `docker.io/istra23/rattle:0.1.0`
  (same digest, sha256:ff09f509...) were published before this repository's tooling existed
  and are not rebuilt. `latest` points to the same image.
- Added: versioned toolchain archive (`rattle-0.1.0-linux-x86_64.tar.gz`, reproducible), archive-based
  Dockerfile for later versions, scripts, smoke/proof tests, examples, GitLab CI template,
  Dev Container, CI and release workflows, documentation.
