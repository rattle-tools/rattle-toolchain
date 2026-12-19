# Migrating from 0.1.0 to 0.2.0

**Nothing you use today is removed.** The 0.1.0 image, archive and checksums stay as published, and `latest` keeps its meaning.

## What changed
- One image became three: `slim`, `full`, `dev` (see [images.md](images.md)).
- New commands `rattle-run`, `rattle-build`, `rattle-check` in every image and in the archive.
- The images no longer run as root by default, except `dev`.
- `latest` now points to the 0.2.0 **dev** image, which is the 0.1.0 image's successor: Bazel, the upstream tree, root, working directory `/opt/rattle/rattle`, the compiler at
  `/opt/rattle/rattle/build/rattle`, `/usr/local/bin/rattle`. The one difference you may notice: Bazel is already configured
  (`/etc/bazel.bazelrc` carries the module override), so the line `echo "common --override_module=rattle=/opt/rattle/rattle" >> ~/.bazelrc` is no longer needed (it is harmless if you keep it).
- The bare tag `0.2.0` is the dev variant, as `0.1.0` was the only variant.

## If you used `ghcr.io/rattle-tools/rattle:0.1.0` or `:latest`
- To keep exactly the old behaviour: pin `0.1.0` (never changes).
- To move to the new one with the same behaviour: use `0.2.0-dev` (or `0.2.0`).
- To get faster proofs, offline builds and a non-root user: use `0.2.0-full`. Your Bazel projects work unchanged (the module override is configured).
  Because it runs as a non-root user, add `--user "$(id -u):$(id -g)" -e HOME=/tmp/rattle-home` when you mount a project.
- To only compile (no proofs) in a tiny image: `0.2.0-slim` with `rattle-run`.

## If you used `setup-rattle`
Nothing changes until you ask: `@v1` keeps defaulting to the version pinned in the action. Set `version: '0.2.0'` to use the new archive
(its checksum is pinned in the action once 0.2.0 is released). The archive's layout is the same, plus `bin/rattle-*` and `lib/rattle-cli.sh`.

## If you used the VS Code extension or the CI templates
Extension 0.2.0 adds commands that use the wrappers and keeps the Bazel commands. The GitLab, Jenkins and Dev Container templates move to the
`full` and `dev` images of 0.2.0 in the same release (their old versions keep working with 0.1.0).

## Rollback
Pin the old tags. Versioned tags are never moved. If a release turns out bad, the fix is a new patch version; floating tags are moved back by hand
by a maintainer (`docker buildx imagetools create -t IMAGE:full IMAGE:0.2.0-full`) and the incident is noted in the changelog.
