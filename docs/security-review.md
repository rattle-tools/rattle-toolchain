# Security review (2026-12-19)

Scope: this repository, `setup-rattle`, the published images and the release flow. Method: reading
the code and workflows, plus the checks listed in validation.md. This is not an audit.

## Artifact integrity
- Upstream source is pinned by commit (`upstream.lock`). The local `upstream/` tree used for the 0.1.0
  archive had no git metadata, but it was later compared with the clean git checkout the bootstrap ran
  from (HEAD `3237c1496bb7566637d2bacf51c67d8c984d4e56`, no modified tracked files): `diff -rq` found only a
  generated `MODULE.bazel.lock` that Bazel wrote under `tests/outside`.
- The archive is reproducible given the same inputs and carries `SHA256SUMS`. Its checksum is recorded
  in `RELEASES.sha256` (this repo) and `checksums.txt` (setup-rattle); the Dockerfile and CI verify it.
- The compiler binary is a local bootstrap artifact; its checksum is pinned. Comments in
  anthropics/rattle#13 report independent bootstraps of the same upstream commit with the same
  SHA-256; we have not verified those reports ourselves.
- Bazel is downloaded with a pinned SHA-256 in the Dockerfile and in setup-rattle.
- `setup-rattle` for a version without a pinned checksum falls back to a checksum published next to
  the release, which protects against corruption but not against a compromised release.

## Findings
| Severity | Finding | Status |
|---|---|---|
| Medium | GitHub Actions are pinned by tag, not commit SHA (both repos and the extension). A moved tag runs new code. | Open. Recommended: pin by SHA and let Dependabot update. |
| Medium | The base image `ubuntu:24.04` is pinned by tag, not digest. | Open. |
| Low | Images run as root (Trivy DS-0002). Accepted for compatibility with the published 0.1.0 image and bind mounts. | Accepted, in `.trivyignore`. |
| Low | The 0.1.0 images were built locally: no SBOM, no provenance attestation. Releases built by CI add both. | Documented. |
| Low | The release workflow also moves `latest`; publishing an older version later would move it backwards. | Open. Guard before releasing 0.1.1. |
| Info | Dependabot major bumps (checkout 7, build-push-action 7, download-artifact 8, hadolint-action 3.5.0) were not applied; the PRs were closed before this review. | Open. |
| Info | `ubuntu 24.04 -> 26.04` bump deliberately not taken (toolchain is built and tested on 24.04). | Decision. |

## Caching
CI shares no Bazel or proof cache. GitLab and Jenkins caches are opt-in and keyed per ref; do not
enable them for untrusted merge requests. Upstream: "A check does not defend against hostile build
files or forged caches."

## Release automation
Tags are never overwritten by the publish script; the publish job is gated by a protected
environment. Not verified from here: that required reviewers and the `v*` tag restriction are
enabled on that environment, and that the GHCR package grants this repository write access.

## Extension (rattle-vscode)
`npm audit --omit=dev`: 0 vulnerabilities. `npm audit` (all): moderate advisories in `css-what` via
`@vscode/vsce` (packaging tool only, not shipped). Build and verify commands are disabled in
untrusted workspaces.
