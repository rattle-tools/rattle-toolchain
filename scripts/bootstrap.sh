#!/usr/bin/env bash
# Reproduces the distributed compiler from source. This is the slow path (4-6 hours on 12 cores,
# 32 GiB RAM, ~100 GB disk) and is NOT run by CI. It wraps upstream's own ./bootstrap.sh and
# invents no flags. Output: artifacts/rattle and artifacts/SHA256SUMS.
#
# Prerequisites (from upstream rattle/README.md): x86-64 Linux with AVX2, rustup, gcc, Bash >= 4.4,
# coreutils >= 8.31, Bazelisk as `bazel`, network access.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
# shellcheck source=/dev/null
source upstream.lock
[ -d upstream/rattle ] || scripts/fetch-upstream.sh
command -v rustup >/dev/null || { echo "error: rustup is required" >&2; exit 1; }
grep -qm1 -w avx2 /proc/cpuinfo || { echo "error: AVX2 required" >&2; exit 1; }
(cd upstream/antt && rustup target add x86_64-unknown-linux-musl)
(cd upstream/rattle && ./bootstrap.sh)
mkdir -p artifacts
install -m 0755 upstream/rattle/build/rattle artifacts/rattle
(cd artifacts && sha256sum rattle > SHA256SUMS)
cat artifacts/SHA256SUMS
echo "pinned in upstream.lock: $COMPILER_SHA256"
if [ "$(cut -d' ' -f1 artifacts/SHA256SUMS)" = "$COMPILER_SHA256" ]; then
  echo "reproduced: checksum matches the distributed compiler"
else
  echo "note: checksum differs from the distributed compiler (toolchain or host differences);" >&2
  echo "      upstream only guarantees that its own stage 4 and stage 5 builds are identical." >&2
fi
