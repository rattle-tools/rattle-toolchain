# Releasing

The releases are prepared locally with the maintainer's release kit (`rattle-release-kit`: archive, tests of every variant, edits to all
repositories on local branches, a report) and published by this repository's `release` workflow. This file is what the workflow does and what to check.

## Order
1. **Prepare** (kit): `bin/new-release --version X.Y.Z [--reuse-compiler PATH]` when the upstream commit did not change, otherwise the full bootstrap. It never pushes.
2. **Push the toolchain branch** and create a **prerelease** that holds the archive and its `.sha256`, *from that branch* (`gh release create vX.Y.Z --target release/vX.Y.Z --prerelease ...`).
   The tag starts the release workflow. For a rehearsal first: `gh workflow run release.yml -f version=X.Y.Z -f dry_run=true` builds, tests and scans all three variants and pushes nothing.
3. **Approve** the `release` environment. The workflow: validates the tag against `VERSION` and the archive against `RELEASES.sha256`; builds each variant and runs the integration
   tests *before* anything is pushed; scans with Trivy; checks that no versioned tag exists; pushes `X.Y.Z-VARIANT` (and the bare `X.Y.Z` for dev) to both registries with an SBOM and
   max-mode provenance; moves the floating tags forward only; checks that both registries serve identical digests for every tag; attaches SBOMs and provenance to the release; and promotes it.
4. **Then** open and merge the toolchain PR (its CI downloads the release archive, so the release has to exist first), then the PRs in the other repositories.
5. `rattle-release-kit/bin/verify-published X.Y.Z`.

## Publishing from a maintainer machine instead
The `full` image needs about 17 GB of memory and 30 GB of disk to build (it proves the standard library once), which is more than a standard GitHub-hosted runner offers, so a maintainer machine can publish the images:
```sh
docker login ghcr.io && docker login            # once
scripts/publish-local.sh slim full dev          # guards, buildx --push with SBOM and provenance, floating tags, digest check
```
It checks the same things as the workflow (clean tree, archive hash recorded in `RELEASES.sha256`, versioned tags not yet present). Then create the prerelease with the archive; when images already exist the workflow's own check stops at "versioned tags must not exist", which is the intended outcome.

## Rules the workflow enforces
- Versioned tags are immutable. A failed or partial release is repaired with a new patch version, never by overwriting.
- Floating tags (`slim`, `full`, `dev`, `latest`) only move forward; `scripts/publish.sh floating` refuses an older version. This is tested against a real local registry (`tests/publish-test.sh`).
- Credentials exist only in the protected `release` environment (`DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`) and the job-scoped `GITHUB_TOKEN`; pull requests cannot reach them.
- Actions are pinned by commit hash (`scripts/pin-actions.sh`), with the tag as a comment so Dependabot can update them.

## Environments
Create `release` (with required reviewers and a `v*` tag rule). The rehearsal uses an environment named `release-dry-run`, which GitHub creates on first use; give it no secrets.
The GHCR package must be public and grant this repository write access.
