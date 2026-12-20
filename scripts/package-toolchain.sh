#!/usr/bin/env bash
# Builds the versioned toolchain archive from the pinned upstream tree and the
# bootstrapped compiler. Does not bootstrap anything.
#
# Usage: scripts/package-toolchain.sh [OUT_DIR]   (default: dist)
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
# shellcheck source=/dev/null
source upstream.lock
version=$(<VERSION)
out=${1:-dist}
name="rattle-${version}-linux-x86_64"
src=${UPSTREAM_DIR:-upstream}
compiler=${COMPILER:-artifacts/rattle}

actual=$(sha256sum "$compiler" | cut -d' ' -f1)
if [ "$actual" != "$COMPILER_SHA256" ]; then
  echo "error: $compiler sha256 $actual != pinned $COMPILER_SHA256" >&2
  exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
dest="$stage/$name"
mkdir -p "$dest/rattle/build" "$dest/antt" "$dest/bin" "$out"

# Module root. Tests, examples and bazel outputs are not needed to use the toolchain.
tar -C "$src/rattle" \
  --exclude='./tests' --exclude='./examples' --exclude='./build' --exclude='./bazel-*' \
  --exclude='./user.bazelrc' -cf - . | tar -C "$dest/rattle" -xf -
# Upstream links these two folders to ../../antt/{lib,port}.
# antt's Rust crates are built from source by Bazel (bazel/antt_src.bzl), so they ship too.
cp -a "$src/antt/lib" "$src/antt/port" "$src/antt/crates" "$src/antt/kernels" "$dest/antt/"
cp "$src/antt/Cargo.toml" "$src/antt/Cargo.lock" "$dest/antt/"
cp "$src/antt/rust-toolchain.toml" "$dest/antt/" 2>/dev/null || true
cp "$src/antt/LICENSE" "$src/antt/NOTICE.md" "$dest/antt/"
cp -a "$src/antt/third_party" "$dest/antt/third_party" 2>/dev/null || true
cp -a "$src/x86-model" "$dest/x86-model"
cp "$src/LICENSE" "$src/NOTICE" "$dest/"
cp NOTICE "$dest/NOTICE.rattle-toolchain"

install -m 0755 "$compiler" "$dest/rattle/build/rattle"
ln -s ../rattle/build/rattle "$dest/bin/rattle"

mkdir -p "$dest/share" "$dest/lib"
cp docker/cli/rattle-cli.sh "$dest/lib/"
cp docker/cli/rattle-run docker/cli/rattle-build docker/cli/rattle-check "$dest/bin/"
chmod 0755 "$dest/bin/"rattle-* "$dest/lib/rattle-cli.sh"
cp integrations/bazel/bazelrc.template "$dest/share/rattle.bazelrc.template"
cp integrations/bazel/INSTALL.md "$dest/INSTALL.md"
cat > "$dest/TOOLCHAIN.json" <<JSON
{
  "name": "rattle-toolchain",
  "version": "$version",
  "unofficial": true,
  "upstream": "$UPSTREAM_REPO",
  "upstream_commit": "$UPSTREAM_COMMIT",
  "bazel": "$BAZEL_VERSION",
  "platform": "linux-x86_64",
  "compiler_sha256": "$COMPILER_SHA256"
}
JSON
(cd "$dest" && find . -type f -o -type l | LC_ALL=C sort | grep -v '^./SHA256SUMS$' \
  | while read -r f; do [ -L "$f" ] || sha256sum "$f"; done > SHA256SUMS)

archive="$out/$name.tar.gz"
if [ -e "$archive" ] && [ -z "${FORCE:-}" ]; then
  echo "error: $archive exists; refusing to overwrite (FORCE=1 to override locally)" >&2
  exit 1
fi
tar -C "$stage" --sort=name --owner=0 --group=0 --numeric-owner \
  --mtime='2026-01-01 00:00:00Z' -cf - "$name" | gzip -9n > "$archive"
(cd "$out" && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256")
echo "wrote $archive"
cat "$archive.sha256"
