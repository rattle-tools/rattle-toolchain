#!/usr/bin/env bash
# The rejected example must fail, and for the intended reason: the unprovable overflow
# obligation of `x + y` (goal `overflow_add-result`). Any other failure is a test failure.
# Usage: negative.sh <examples/formal-verification>
set -uo pipefail
. "$(dirname "$0")/../lib.sh"
cd "${1:?project dir}" || exit 1
log=$(mktemp); trap 'rm -f "$log"' EXIT
if bazel build //rejected >"$log" 2>&1; then
  cat "$log"; fail "rejected crate unexpectedly built; proof checking is not effective"
fi
grep -q "has goals that its tactic doesn't prove" "$log" || { cat "$log"; fail "failed, but not on an unproved goal"; }
grep -q 'goal overflow_add-result' "$log" || { cat "$log"; fail "failed, but not on the overflow obligation"; }
pass "rejected crate: build failed on unprovable goal overflow_add-result"
