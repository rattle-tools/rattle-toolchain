#!/usr/bin/env bash
# Image publication guard. Never overwrites an existing versioned tag.
#
#   publish.sh exists <image-ref>          exit 0 if the reference exists in its registry
#   publish.sh push <local-image> [VERSION] push :VERSION to both registries unless it exists;
#                                          also moves :latest when PUBLISH_LATEST=1
#   publish.sh verify [VERSION]            check both registries serve the same digest
#
# Registries: ghcr.io/rattle-tools/rattle and docker.io/istra23/rattle. Requires prior `docker login`.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
registries=(ghcr.io/rattle-tools/rattle docker.io/istra23/rattle)

digest() { docker buildx imagetools inspect "$1" 2>/dev/null | sed -n 's/^Digest:[[:space:]]*//p' | head -1; }

case "${1:-}" in
  exists) [ -n "$(digest "${2:?image ref}")" ] ;;
  push)
    local_image=${2:?local image}; version=${3:-$(<"$root/VERSION")}
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: bad version $version" >&2; exit 1; }
    for r in "${registries[@]}"; do
      if [ -n "$(digest "$r:$version")" ]; then
        echo "SKIP $r:$version already exists; versioned tags are immutable"; continue
      fi
      docker tag "$local_image" "$r:$version"; docker push "$r:$version"
      if [ "${PUBLISH_LATEST:-}" = 1 ]; then docker tag "$local_image" "$r:latest"; docker push "$r:latest"; fi
    done ;;
  verify)
    version=${2:-$(<"$root/VERSION")}
    a=$(digest "${registries[0]}:$version"); b=$(digest "${registries[1]}:$version")
    [ -n "$a" ] && [ -n "$b" ] || { echo "FAIL missing tag $version" >&2; exit 1; }
    [ "$a" = "$b" ] || { echo "FAIL digests differ: $a vs $b" >&2; exit 1; }
    echo "OK both registries serve $a for $version" ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
