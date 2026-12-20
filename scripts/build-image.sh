#!/usr/bin/env bash
# Builds one image variant from the toolchain archive. Does not push.
# Usage: scripts/build-image.sh VARIANT [TAG]      VARIANT: slim | full | dev     (default TAG: rattle:VERSION-VARIANT-local)
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
# shellcheck source=/dev/null
source upstream.lock
version=$(<VERSION)
variant=${1:?usage: build-image.sh slim|full|dev [TAG]}
case $variant in slim|full|dev) ;; *) echo "error: variant must be slim, full or dev" >&2; exit 2 ;; esac
tag=${2:-rattle:$version-$variant-local}
archive=dist/rattle-$version-linux-x86_64.tar.gz
[ -f "$archive" ] || scripts/package-toolchain.sh dist
sha=$(cut -d' ' -f1 "$archive.sha256")
docker build --target "$variant" \
  --build-arg VERSION="$version" \
  --build-arg ARCHIVE_SHA256="$sha" \
  --build-arg COMPILER_SHA256="$COMPILER_SHA256" \
  --build-arg UPSTREAM_COMMIT="$UPSTREAM_COMMIT" \
  --build-arg UPSTREAM_REPO="$UPSTREAM_REPO" \
  --build-arg BAZEL_VERSION="$BAZEL_VERSION" \
  --build-arg BAZEL_SHA256="$BAZEL_SHA256" \
  --build-arg VCS_REF="$(git rev-parse HEAD 2>/dev/null || echo unknown)" \
  --build-arg BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  -t "$tag" .
echo "built $tag"
