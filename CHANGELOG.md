# Changelog

Format follows Keep a Changelog; versions follow the toolchain archive version.

## 0.1.0 - unreleased (archive); images published
- Upstream: anthropics/rattle at 3237c1496bb7566637d2bacf51c67d8c984d4e56, Bazel 9.3.1.
- Container images `ghcr.io/rattle-tools/rattle:0.1.0` and `docker.io/istra23/rattle:0.1.0`
  (same digest, sha256:ff09f509...) were published before this repository's tooling existed
  and are not rebuilt. `latest` points to the same image.
- Added: versioned toolchain archive (`rattle-0.1.0-linux-x86_64.tar.gz`, reproducible), archive-based
  Dockerfile for later versions, scripts, smoke/proof tests, examples, GitLab CI template,
  Dev Container, CI and release workflows, documentation.
