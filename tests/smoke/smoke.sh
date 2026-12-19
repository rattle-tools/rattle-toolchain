#!/usr/bin/env bash
# Smoke test of an installed toolchain: `rattle` and `bazel` are on PATH and TOOLCHAIN.json is
# next to the install (RATTLE_HOME, default /opt/rattle).
set -euo pipefail
. "$(dirname "$0")/../lib.sh"
home=${RATTLE_HOME:-/opt/rattle}

command -v rattle >/dev/null || fail "rattle not on PATH"
pass "rattle on PATH"

out=$(rattle 2>&1 || true)
grep -q '^usage: rattle STEP' <<<"$out" || fail "unexpected rattle usage output"
pass "rattle prints usage"

bin=$(readlink -f "$(command -v rattle)")
expected=$(sed -n 's/.*"compiler_sha256": "\([0-9a-f]*\)".*/\1/p' "$home/TOOLCHAIN.json")
[ -n "$expected" ] || fail "no compiler_sha256 in $home/TOOLCHAIN.json"
actual=$(sha256sum "$bin" | cut -d' ' -f1)
[ "$actual" = "$expected" ] || fail "compiler checksum $actual != $expected"
pass "compiler sha256 matches TOOLCHAIN.json"

grep -Eq 'statically linked|not a dynamic executable' <<<"$(ldd "$bin" 2>&1 || true)" || fail "compiler is not statically linked"
pass "compiler is statically linked"

grep -qm1 -w avx2 /proc/cpuinfo || fail "CPU lacks AVX2 (required by Rattle)"
pass "CPU supports AVX2"

command -v bazel >/dev/null || fail "bazel not on PATH"
v=$(bazel --version | awk '{print $2}')
[ "$v" = "$(sed -n 's/.*"bazel": "\([^"]*\)".*/\1/p' "$home/TOOLCHAIN.json")" ] || fail "bazel $v differs from TOOLCHAIN.json"
pass "bazel $v"
