#!/usr/bin/env bash
# Host-side wrapper: runs a command against the toolchain archive in a clean container.
# Usage: scripts/cleanroom.sh <example-dir> <command...>
#   e.g. scripts/cleanroom.sh examples/hello-world bash -c 'bazel build //... && bazel-bin/hello'
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
example=$(cd "$1" && pwd); shift
version=$(<"$root/VERSION")
archive=${ARCHIVE:-$root/dist/rattle-$version-linux-x86_64.tar.gz}
docker image inspect rattle-cleanroom >/dev/null 2>&1 \
  || docker build -q -t rattle-cleanroom -f "$root/tests/smoke/cleanroom.Dockerfile" "$root/tests/smoke" >/dev/null
exec docker run --rm \
  -v "$archive":/archive.tar.gz:ro \
  -v "$root/tests/smoke/cleanroom.sh":/cleanroom.sh:ro \
  -v "$example":/example:ro \
  -v "$root/tests":/tests:ro \
  ${BAZEL_CACHE_VOLUME:+-v "$BAZEL_CACHE_VOLUME":/home/dev/.cache} \
  rattle-cleanroom /cleanroom.sh /archive.tar.gz /example "$@"
