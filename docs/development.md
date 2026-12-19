# Development and releasing

```sh
make package image test   # archive -> image -> smoke+proof tests (needs artifacts/rattle, upstream/)
make test-cleanroom       # archive-only test in a fresh Ubuntu container
make lint
```

Local inputs (ignored by Git): `upstream/` (`scripts/fetch-upstream.sh`) and `artifacts/rattle`
(`scripts/bootstrap.sh`, slow). `scripts/package-toolchain.sh` refuses a compiler whose SHA-256
differs from `upstream.lock` and refuses to overwrite an existing archive.

## Cutting a release (new version X.Y.Z)
1. Bump `VERSION`, `CHANGELOG.md`; update `upstream.lock` if upstream/compiler changed.
2. `make package`; run `make test-cleanroom` and `make image test`.
3. Append the archive checksum to `RELEASES.sha256` and commit.
4. Create a prerelease with the assets (this creates the tag): 
   `gh release create vX.Y.Z --prerelease dist/rattle-X.Y.Z-linux-x86_64.tar.gz dist/rattle-X.Y.Z-linux-x86_64.tar.gz.sha256`
5. The `release` workflow validates, builds, tests, publishes images (skipping tags that exist),
   verifies both registries, and promotes the release.
6. Add the checksum to `setup-rattle/checksums.txt` and tag a new action release if needed.

## Repository secrets
Environment `release` (with required reviewers): `DOCKERHUB_USERNAME` (`istra23`) and
`DOCKERHUB_TOKEN` (a Docker Hub access token with read/write on `istra23/rattle`). GHCR uses
`GITHUB_TOKEN` with `packages: write` only in the publish job. Make the GHCR package public in
the package settings.

## Known gaps
- The image runs as root (Trivy DS-0002, ignored in `.trivyignore`). Moving to a non-root user
  needs testing of bind-mounted projects and the Bazel cache location first.
