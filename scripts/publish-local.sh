#!/usr/bin/env bash
# Publishes image variants of the release in VERSION from a maintainer machine (WSL or Linux). It does what the release workflow's
# push step does, with the same guards: a clean committed tree, an archive whose hash is recorded in RELEASES.sha256, versioned tags that
# do not exist yet, SBOM and max-mode provenance attached, floating tags moved forward only, digests equal in both registries.
# Needs docker logged in to both registries (docker login ghcr.io; docker login). Pushes images only: no git push, no release, no tag.
#
# Usage: scripts/publish-local.sh VARIANT...      e.g.  scripts/publish-local.sh slim full dev
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
[ $# -gt 0 ] || { echo "usage: publish-local.sh VARIANT..." >&2; exit 2; }
# shellcheck source=/dev/null
source upstream.lock
version=$(<VERSION)
archive=dist/rattle-$version-linux-x86_64.tar.gz
[ -z "$(git status --porcelain)" ] || { echo "error: the working tree is not clean; commit first so the image records the exact commit" >&2; exit 1; }
[ -f "$archive" ] || { echo "error: $archive not found (scripts/package-toolchain.sh dist)" >&2; exit 1; }
have=$(sha256sum "$archive" | cut -d' ' -f1)
grep -q "^$have  rattle-$version-linux-x86_64.tar.gz$" RELEASES.sha256 || { echo "error: the archive hash $have is not recorded in RELEASES.sha256" >&2; exit 1; }
for v in "$@"; do case $v in slim|full|dev) ;; *) echo "error: bad variant $v" >&2; exit 2 ;; esac; done
for v in "$@"; do scripts/publish.sh check-new "$version" "$v"; done
commit=$(git rev-parse HEAD)
for v in "$@"; do
  tags=(-t "ghcr.io/rattle-tools/rattle:$version-$v" -t "docker.io/istra23/rattle:$version-$v")
  [ "$v" != dev ] || tags+=(-t "ghcr.io/rattle-tools/rattle:$version" -t "docker.io/istra23/rattle:$version")
  echo "== pushing $version-$v"
  docker buildx build --target "$v" --platform linux/amd64 --push --sbom=true --provenance=mode=max "${tags[@]}" \
    --build-arg VERSION="$version" --build-arg ARCHIVE_SHA256="$have" --build-arg COMPILER_SHA256="$COMPILER_SHA256" \
    --build-arg UPSTREAM_COMMIT="$UPSTREAM_COMMIT" --build-arg UPSTREAM_REPO="$UPSTREAM_REPO" \
    --build-arg BAZEL_VERSION="$BAZEL_VERSION" --build-arg BAZEL_SHA256="$BAZEL_SHA256" \
    --build-arg VCS_REF="$commit" --build-arg BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" .
  scripts/publish.sh floating "$version" "$v"
done
scripts/publish.sh verify "$version" "$@"
