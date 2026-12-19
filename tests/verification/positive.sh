#!/usr/bin/env bash
# The verified example must build, which means every proof obligation was discharged.
# Usage: positive.sh <examples/formal-verification>
set -euo pipefail
. "$(dirname "$0")/../lib.sh"
cd "${1:?project dir}"
bazel build //verified || fail "verified crate did not build"
pass "verified crate: all proof obligations discharged"
