#!/usr/bin/env bash
# Image publication guards. Versioned tags are immutable; floating tags only move forward.
#
#   publish.sh exists REF                      exit 0 if the reference exists in its registry
#   publish.sh check-new VERSION VARIANT       exit 1 if any versioned tag for this release already exists in any registry
#   publish.sh floating VERSION VARIANT        point the floating tags at VERSION-VARIANT (same digest, no rebuild), but only if
#                                              VERSION is newer than what they carry now. Floating tags: VARIANT, and for dev also
#                                              latest. The bare VERSION tag (dev) is immutable like any versioned tag.
#   publish.sh verify VERSION [VARIANT...]     all registries serve the same digest for every tag of the release
#
# Registries come from $REGISTRIES (space separated, default: ghcr.io/rattle-tools/rattle docker.io/istra23/rattle).
# Nothing here pushes a versioned tag: that is done by the release workflow's build step, after check-new.
set -euo pipefail
read -r -a registries <<<"${REGISTRIES:-ghcr.io/rattle-tools/rattle docker.io/istra23/rattle}"

digest() { docker buildx imagetools inspect "$1" 2>/dev/null | sed -n 's/^Digest:[[:space:]]*//p' | head -1; }
# The version label of what a tag currently points to (empty if the tag does not exist).
label_version() {
  local ref=$1 raw platform_digest
  raw=$(docker buildx imagetools inspect --raw "$ref" 2>/dev/null) || return 0
  platform_digest=$(python3 -c '
import json, sys
d = json.load(sys.stdin)
m = [x for x in d.get("manifests", []) if x.get("platform", {}).get("architecture") == "amd64" and x.get("platform", {}).get("os") == "linux"]
print(m[0]["digest"] if m else "")' <<<"$raw" 2>/dev/null) || platform_digest=""
  if [ -n "$platform_digest" ]; then ref="${ref%@*}"; ref="${ref%:*}@$platform_digest"; fi
  docker buildx imagetools inspect --format '{{json .Image}}' "$ref" 2>/dev/null \
    | python3 -c 'import json,sys; d=json.load(sys.stdin); print((d.get("config") or {}).get("Labels",{}).get("org.opencontainers.image.version",""))' 2>/dev/null || true
}
semver_gt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }
variant_ok() { case $1 in slim|full|dev) ;; *) echo "error: variant must be slim, full or dev" >&2; exit 2 ;; esac; }
version_ok() { [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: bad version $1" >&2; exit 2; }; }

case "${1:-}" in
  exists) [ -n "$(digest "${2:?image ref}")" ] ;;
  check-new)
    v=${2:?version}; variant=${3:?variant}; version_ok "$v"; variant_ok "$variant"
    tags=("$v-$variant"); [ "$variant" != dev ] || tags+=("$v")
    rc=0
    for r in "${registries[@]}"; do for t in "${tags[@]}"; do
      if [ -n "$(digest "$r:$t")" ]; then echo "EXISTS $r:$t (versioned tags are immutable)" >&2; rc=1; fi
    done; done
    exit $rc ;;
  floating)
    v=${2:?version}; variant=${3:?variant}; version_ok "$v"; variant_ok "$variant"
    floating=("$variant"); [ "$variant" != dev ] || floating+=(latest)
    for r in "${registries[@]}"; do
      src="$r:$v-$variant"; [ -n "$(digest "$src")" ] || { echo "error: $src does not exist" >&2; exit 1; }
      for f in "${floating[@]}"; do
        cur=$(label_version "$r:$f")
        # Compare on the numeric part of "X.Y.Z-variant". `latest` before 0.2.0 carries the legacy "0.1.0"-style label or none.
        cur_num=${cur%%-*}
        if [ -n "$cur_num" ] && [[ $cur_num =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && ! semver_gt "$v" "$cur_num"; then
          echo "SKIP $r:$f carries $cur_num; $v is not newer (floating tags only move forward)"; continue
        fi
        docker buildx imagetools create -t "$r:$f" "$src" >/dev/null
        echo "MOVED $r:$f -> $v-$variant"
      done
    done ;;
  verify)
    v=${2:?version}; shift 2; variants=("${@:-slim full dev}"); read -r -a variants <<<"${variants[*]}"
    rc=0
    for variant in "${variants[@]}"; do
      variant_ok "$variant"
      tags=("$v-$variant" "$variant"); [ "$variant" != dev ] || tags+=("$v" latest)
      for t in "${tags[@]}"; do
        first=""
        for r in "${registries[@]}"; do
          d=$(digest "$r:$t")
          if [ -z "$d" ]; then echo "FAIL $r:$t missing" >&2; rc=1; continue; fi
          if [ -z "$first" ]; then first=$d; elif [ "$d" != "$first" ]; then echo "FAIL $t: $r serves $d, expected $first" >&2; rc=1; fi
        done
        [ -z "$first" ] || echo "OK   $t $first"
      done
    done
    exit $rc ;;
  *) sed -n '2,15p' "$0"; exit 2 ;;
esac
