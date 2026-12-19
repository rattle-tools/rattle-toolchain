#!/usr/bin/env bash
# Builds and runs the hello-world example. Usage: hello.sh <examples/hello-world>
set -euo pipefail
. "$(dirname "$0")/../lib.sh"
cd "${1:?project dir}"
bazel build //... >/dev/null 2>&1 || { bazel build //... ; fail "hello-world build"; }
out=$(bazel-bin/hello)
[ "$out" = "Hello from Rattle" ] || fail "unexpected output: $out"
pass "hello-world builds and prints expected output"
