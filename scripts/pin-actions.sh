#!/usr/bin/env bash
# Pins every `uses: owner/repo@TAG` in the given workflow/action files to the commit that TAG points to now,
# keeping the tag as a comment so Dependabot can keep updating it:   uses: actions/checkout@<sha> # v7
# Local actions (./path) and already pinned references (40 hex characters) are left alone.
# Usage: scripts/pin-actions.sh FILE...        Needs the GitHub CLI (gh) and network access.
set -euo pipefail
[ $# -gt 0 ] || { echo "usage: pin-actions.sh FILE..." >&2; exit 2; }
declare -A cache
for f in "$@"; do
  tmp=$(mktemp)
  while IFS= read -r line; do
    if [[ $line =~ ^([[:space:]-]*uses:[[:space:]]*)([A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+)@([A-Za-z0-9_.-]+)([[:space:]]*#.*)?$ ]]; then
      prefix=${BASH_REMATCH[1]} action=${BASH_REMATCH[2]} tag=${BASH_REMATCH[3]}
    else
      prefix="" action="" tag=""
    fi
    if [ -n "$action" ] && [[ ! $tag =~ ^[0-9a-f]{40}$ ]]; then
      repo=$(cut -d/ -f1,2 <<<"$action")
      key="$repo@$tag"
      if [ -z "${cache[$key]:-}" ]; then
        cache[$key]=$(gh api "repos/$repo/commits/$tag" --jq .sha) || { echo "cannot resolve $key" >&2; exit 1; }
      fi
      printf '%s%s@%s # %s\n' "$prefix" "$action" "${cache[$key]}" "$tag" >> "$tmp"
    else
      printf '%s\n' "$line" >> "$tmp"
    fi
  done < "$f"
  if ! cmp -s "$f" "$tmp"; then cat "$tmp" > "$f"; echo "pinned $f"; fi
  rm -f "$tmp"
done
