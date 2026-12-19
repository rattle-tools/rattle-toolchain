#!/usr/bin/env bash
# Builds the toolchain image from the toolchain archive. Does not push.
# Usage: scripts/build-image.sh [TAG]   (default tag: rattle:dev)
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
# shellcheck source=/dev/null
source upstream.lock
version=$(<VERSION)
tag=${1:-rattle:dev}
archive=dist/rattle-$version-linux-x86_64.tar.gz
[ -f "$archive" ] || scripts/package-toolchain.sh dist
sha=$(cut -d' ' -f1 "$archive.sha256")
docker build \
  --build-arg VERSION="$version" \
  --build-arg ARCHIVE_SHA256="$sha" \
  --build-arg UPSTREAM_COMMIT="$UPSTREAM_COMMIT" \
  --build-arg BAZEL_VERSION="$BAZEL_VERSION" \
  --build-arg BAZEL_SHA256="$BAZEL_SHA256" \
  --build-arg VCS_REF="$(git rev-parse HEAD 2>/dev/null || echo unknown)" \
  --build-arg BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  -t "$tag" .
