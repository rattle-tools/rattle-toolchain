#!/usr/bin/env bash
# Runs the smoke and verification tests against an image, with the examples and tests mounted
# read-only (they are copied inside the container, so the host tree is never modified).
# Usage: scripts/verify.sh [IMAGE]    (default: rattle:dev)
# Env:   BAZEL_CACHE_VOLUME  named Docker volume to reuse Bazel's cache between runs
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
image=${1:-rattle:dev}
docker run --rm \
  -v "$root/examples":/src/examples:ro \
  -v "$root/tests":/src/tests:ro \
  ${BAZEL_CACHE_VOLUME:+-v "$BAZEL_CACHE_VOLUME":/root/.cache} \
  "$image" bash -euo pipefail -c '
    cp -r /src/examples /work && cd /work
    /src/tests/smoke/smoke.sh
    /src/tests/smoke/hello.sh hello-world
    /src/tests/verification/positive.sh formal-verification
    /src/tests/verification/negative.sh formal-verification
    echo "ALL TESTS PASSED"'
