#!/usr/bin/env bash
# Fetches the pinned upstream source into ./upstream (ignored by Git) and verifies the commit.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
# shellcheck source=/dev/null
source upstream.lock
dir=${1:-upstream}
if [ -e "$dir/.git" ]; then
  git -C "$dir" fetch --quiet origin "$UPSTREAM_COMMIT"
else
  [ ! -e "$dir" ] || { echo "error: $dir exists and is not a git checkout; move it away first" >&2; exit 1; }
  git init -q "$dir"
  git -C "$dir" remote add origin "$UPSTREAM_REPO"
  git -C "$dir" fetch --quiet --depth 1 origin "$UPSTREAM_COMMIT"
fi
git -C "$dir" checkout --quiet --detach FETCH_HEAD
actual=$(git -C "$dir" rev-parse HEAD)
[ "$actual" = "$UPSTREAM_COMMIT" ] || { echo "error: got $actual, expected $UPSTREAM_COMMIT" >&2; exit 1; }
echo "upstream at $actual"
