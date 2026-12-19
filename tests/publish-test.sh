#!/usr/bin/env bash
# Tests scripts/publish.sh against a throwaway local registry (two repositories standing in for GHCR and Docker Hub),
# with images built the way the release builds them (buildx, SBOM and max provenance attestations).
# Usage: tests/publish-test.sh      Needs Docker with buildx. Pushes nothing outside localhost.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
fails=0; ok() { echo "PASS $*"; }; bad() { echo "FAIL $*"; fails=$((fails + 1)); }
port=5057
docker rm -f rt-registry >/dev/null 2>&1
docker run -d --rm --name rt-registry -p 127.0.0.1:$port:5000 registry:2 >/dev/null || { echo "cannot start a local registry"; exit 2; }
docker buildx rm rt-builder >/dev/null 2>&1
docker buildx create --name rt-builder --driver docker-container --driver-opt network=host >/dev/null
cleanup() { docker rm -f rt-registry >/dev/null 2>&1; docker buildx rm rt-builder >/dev/null 2>&1; rm -rf "$ctx"; }
ctx=$(mktemp -d); trap cleanup EXIT
printf 'FROM alpine:3.21\nARG V\nLABEL org.opencontainers.image.version="$V"\n' > "$ctx/Dockerfile"
export REGISTRIES="localhost:$port/rt/a localhost:$port/rt/b"
P="$root/scripts/publish.sh"

# push VERSION VARIANT [LABEL]: build once, push the versioned tags to both repositories with attestations
push() {
  local v=$1 variant=$2 label=${3:-$1-$2} tags=() r
  for r in $REGISTRIES; do tags+=(-t "$r:$v-$variant"); [ "$variant" != dev ] || tags+=(-t "$r:$v"); done
  docker buildx build --builder rt-builder --provenance=mode=max --sbom=true --push --build-arg V="$label" "${tags[@]}" "$ctx" >/dev/null 2>&1
}
digest() { docker buildx imagetools inspect "$1" 2>/dev/null | sed -n 's/^Digest:[[:space:]]*//p' | head -1; }

"$P" check-new 0.2.0 slim >/dev/null 2>&1 && ok "check-new passes when nothing exists" || bad "check-new on an empty registry"
push 0.2.0 slim || bad "could not push the test image"
"$P" check-new 0.2.0 slim >/dev/null 2>&1 && bad "check-new must fail for an existing versioned tag" || ok "check-new refuses an existing versioned tag (immutability)"
"$P" check-new 0.2.1 slim >/dev/null 2>&1 && ok "check-new allows a different version" || bad "check-new 0.2.1"

out=$("$P" floating 0.2.0 slim 2>&1); echo "$out" | grep -c MOVED | grep -q 2 && ok "floating tag 'slim' created in both registries" || bad "floating create: $out"
for r in $REGISTRIES; do [ "$(digest "$r:slim")" = "$(digest "$r:0.2.0-slim")" ] && ok "$r:slim has the digest of 0.2.0-slim" || bad "digest mismatch in $r"; done
"$P" verify 0.2.0 slim >/dev/null 2>&1 && ok "verify: both registries agree for every slim tag" || bad "verify after floating"

push 0.1.9 slim || bad "push 0.1.9"
out=$("$P" floating 0.1.9 slim 2>&1); echo "$out" | grep -c SKIP | grep -q 2 && ok "an older version does NOT move the floating tag back" || bad "floating moved backwards: $out"
[ "$(digest "localhost:$port/rt/a:slim")" = "$(digest "localhost:$port/rt/a:0.2.0-slim")" ] && ok "slim still points at 0.2.0" || bad "slim moved"
"$P" floating 0.2.0 slim 2>&1 | grep -c SKIP | grep -q 2 && ok "re-running the same version is a no-op (SKIP)" || bad "same-version rerun"
push 0.3.0 slim || bad "push 0.3.0"
"$P" floating 0.3.0 slim 2>&1 | grep -c MOVED | grep -q 2 && ok "a newer version moves the floating tag forward" || bad "forward move"
[ "$(digest "localhost:$port/rt/b:slim")" = "$(digest "localhost:$port/rt/b:0.3.0-slim")" ] && ok "slim now points at 0.3.0" || bad "slim not at 0.3.0"

# dev: bare version tag is immutable, `latest` moves with dev. A pre-existing legacy latest (no version label) may be replaced.
printf 'FROM alpine:3.21\n' > "$ctx/Dockerfile.legacy"
for r in $REGISTRIES; do docker buildx build --builder rt-builder -f "$ctx/Dockerfile.legacy" --push -t "$r:latest" "$ctx" >/dev/null 2>&1; done
push 0.2.0 dev || bad "push dev"
"$P" check-new 0.2.0 dev >/dev/null 2>&1 && bad "bare version tag of dev must be immutable too" || ok "dev: both 0.2.0-dev and the bare 0.2.0 are protected"
"$P" floating 0.2.0 dev 2>&1 | grep -c MOVED | grep -q 4 && ok "dev moves 'dev' and 'latest' (replacing a legacy latest without a version label)" || bad "dev floating"
"$P" verify 0.2.0 dev >/dev/null 2>&1 && ok "verify dev: 0.2.0-dev, dev, 0.2.0 and latest agree across registries" || bad "verify dev"
"$P" verify 0.2.0 full >/dev/null 2>&1 && bad "verify must fail for a variant that was never pushed" || ok "verify fails when a tag is missing"
"$P" floating 0.2.0 bogus >/dev/null 2>&1; [ $? = 2 ] && ok "unknown variant is rejected" || bad "bogus variant accepted"
"$P" floating 1.2 slim >/dev/null 2>&1; [ $? = 2 ] && ok "malformed version is rejected" || bad "bad version accepted"

echo; echo "failures: $fails"; exit "$fails"
