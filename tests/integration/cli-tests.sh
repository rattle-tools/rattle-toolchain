#!/usr/bin/env bash
# Integration tests of rattle-run / rattle-build / rattle-check inside an image variant.
# Usage: tests/integration/cli-tests.sh IMAGE VARIANT [--slow]
#   VARIANT: slim | full | dev.   --slow adds proved builds in dev (its proof cache starts cold: minutes and ~17 GB RAM).
# Nothing is mocked: every test starts the real image and the real compiler.
set -u
image=${1:?image} variant=${2:?variant}; slow=${3:-}
here=$(cd "$(dirname "$0")" && pwd)
fails=0; total=0
ok()  { total=$((total + 1)); echo "PASS $*"; }
bad() { total=$((total + 1)); fails=$((fails + 1)); echo "FAIL $*"; }
W=$(mktemp -d); trap 'docker run --rm -v "$W":/w alpine sh -c "rm -rf /w/* /w/.[!.]*" >/dev/null 2>&1; rm -rf "$W"' EXIT
cp -R "$here/fixtures/." "$W/"
chmod 777 "$W"   # the container's user may differ from the host's; permission tests below use their own directories
uid=$(id -u); gid=$(id -g)

# run ARGS... : runs in the image with $W mounted at /src; sets OUT and RC
run() { OUT=$(docker run --rm -v "$W":/src -w /src "$image" "$@" 2>&1); RC=$?; }
runx() { # extra docker args first, separated by --
  local extra=(); while [ "$1" != -- ]; do extra+=("$1"); shift; done; shift
  OUT=$(docker run --rm "${extra[@]}" -v "$W":/src -w /src "$image" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }

echo "== $image ($variant)"
run rattle-run --version
[ $RC = 0 ] && has "variant: $variant" && has "f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0" && ok "--version reports the variant and the compiler hash" || bad "--version ($RC) $OUT"
for t in run build check; do run rattle-$t --help; [ $RC = 0 ] && has "usage: rattle-$t" && ok "rattle-$t --help" || bad "rattle-$t --help"; done

run rattle-run hello.rs
[ $RC = 0 ] && has "Hello from Rattle!" && ok "hello world compiles and runs" || bad "hello world ($RC): $OUT"
if [ "$variant" = slim ] || [ "$variant" = dev ]; then
  has "UNPROVED" && ok "unproved mode is announced" || bad "no UNPROVED banner"
fi
run rattle-run --unproved hello.rs
[ $RC = 0 ] && has "UNPROVED" && has "Hello from Rattle!" && ok "--unproved works and says so" || bad "--unproved ($RC)"
run rattle-run --release hello.rs
[ $RC = 0 ] && has "Hello from Rattle!" && ok "--release (O3) builds and runs" || bad "--release ($RC): $OUT"

run rattle-run --unproved stdimport.rs
[ $RC = 0 ] && [ "$(tail -1 <<<"$OUT")" = 2 ] && ok "standard library import (HashMap)" || bad "std import ($RC): $OUT"

run rattle-run --unproved bad-syntax.rs
[ $RC = 1 ] && has "error: expected \`}\`" && has "bad-syntax.rs:3:2" && ok "invalid syntax: exit 1 with a located message" || bad "invalid syntax ($RC): $OUT"
run rattle-check --unproved bad-type.rs
[ $RC = 1 ] && has "expected \`u8\`, found \`&str\`" && has "REJECTED" && ok "rattle-check rejects a type error" || bad "check type error ($RC): $OUT"
run rattle-check --unproved hello.rs
[ $RC = 0 ] && has "proofs were NOT checked" && ok "rattle-check passes and says proofs were not checked" || bad "check ok ($RC): $OUT"

run rattle-run --unproved exitcode.rs -- a b
[ $RC = 3 ] && ok "rattle-run returns the program's own exit status (3)" || bad "exit status ($RC)"
run rattle-run --unproved multi
[ $RC = 0 ] && has "multi-file ok" && ok "multi-file project (crate folder)" || bad "multi-file ($RC): $OUT"
cp "$W/hello.rs" "$W/hello world.rs"; mkdir -p "$W/my dir"; chmod 777 "$W/my dir"
run rattle-build --unproved "hello world.rs" -o "my dir/out bin" -q
[ $RC = 0 ] && [ -x "$W/my dir/out bin" ] && [ "$("$W/my dir/out bin")" = "Hello from Rattle!" ] && ok "paths with spaces (input and output)" || bad "spaces ($RC): $OUT"
run rattle-run --bogus hello.rs
[ $RC = 2 ] && has "unknown option" && ok "unknown option: exit 2" || bad "unknown option ($RC)"
run rattle-run nonexistent.rs
[ $RC = 2 ] && has "not a file or a folder" && ok "missing input: exit 2" || bad "missing input ($RC)"

# --- proofs -----------------------------------------------------------------------------------------
if [ "$variant" = slim ]; then
  run rattle-run --proved hello.rs
  [ $RC = 2 ] && has "not available in the slim image" && has "full" && ok "--proved is rejected in slim (exit 2) with a pointer to full" || bad "slim --proved ($RC): $OUT"
  run rattle-check --proved verified
  [ $RC = 2 ] && ok "rattle-check --proved is rejected in slim" || bad "slim check --proved ($RC)"
  runx -- bazel --version; [ $RC != 0 ] && ok "slim contains no Bazel" || bad "bazel found in slim"
else
  if [ "$variant" = full ] || [ -n "$slow" ]; then
    run rattle-check --proved verified
    [ $RC = 0 ] && has "PROVED" && has "every proof obligation was discharged" && ok "proof verification succeeds (verified crate)" || bad "proved ok ($RC): $(tail -5 <<<"$OUT")"
    run rattle-check --proved rejected
    [ $RC = 1 ] && has "goal overflow_add-result" && has "REJECTED" && ok "intentionally failing proof is rejected on the intended goal" || bad "proved fail ($RC): $(tail -8 <<<"$OUT")"
    run rattle-run --proved hello.rs
    [ $RC = 0 ] && has "PROVED" && has "Hello from Rattle!" && ok "rattle-run --proved builds, proves and runs" || bad "run --proved ($RC): $(tail -5 <<<"$OUT")"
  fi
  [ "$variant" != full ] || { run rattle-run hello.rs; has "mode: PROVED" && ok "full: proofs are the default mode" || bad "full default mode is not proved: $OUT"; }
fi

# --- offline --------------------------------------------------------------------------------------------
runx --network none -- rattle-run --unproved hello.rs
[ $RC = 0 ] && has "Hello from Rattle!" && ok "offline: unproved build and run with --network none" || bad "offline unproved ($RC): $OUT"
if [ "$variant" = full ]; then
  runx --network none -- rattle-check --proved verified
  [ $RC = 0 ] && ok "offline: proved check with --network none (baked caches)" || bad "offline proved ($RC): $(tail -6 <<<"$OUT")"
fi

# --- permissions and ownership ---------------------------------------------------------------------------
mkdir -p "$W/own"; chmod 755 "$W/own"; cp "$W/hello.rs" "$W/own/"
runx --user "$uid:$gid" -- rattle-build --unproved own/hello.rs -o own/hello -q
[ $RC = 0 ] && [ "$(stat -c %u "$W/own/hello")" = "$uid" ] && ok "--user uid:gid: the artifact is owned by the host user" || bad "owner with --user ($RC): $OUT"
mkdir -p "$W/own2"; chown "$uid:$gid" "$W/own2" 2>/dev/null; cp "$W/hello.rs" "$W/own2/"
runx --user 0:0 -- rattle-build --unproved own2/hello.rs -o own2/hello -q
[ $RC = 0 ] && [ "$(stat -c %u "$W/own2/hello")" = "$uid" ] && ok "running as root: the artifact is handed to the directory's owner" || bad "owner as root ($RC): $OUT"
mkdir -p "$W/locked"; chmod 555 "$W/locked"
runx --user 4242:4242 -- rattle-build --unproved hello.rs -o locked/hello -q
[ $RC = 2 ] && has "cannot write to" && has "--user" && ok "unwritable output directory: clear error with the --user hint" || bad "unwritable dir ($RC): $OUT"
if [ "$variant" != dev ]; then
  runx -- sh -c 'id -u'; [ "$OUT" != 0 ] && ok "default user is not root (uid $OUT)" || bad "default user is root"
else
  runx -- sh -c 'id -u'; [ "$OUT" = 0 ] && ok "dev keeps root as the default user (0.1.0 compatible)" || bad "dev user is $OUT"
fi
if [ "$variant" = slim ] || [ "$variant" = full ]; then
  run sh -c 'ls /opt/rattle/notices | tr "\n" " "'
  has "LICENSE" && has "NOTICE" && has "rattle-third_party" && ok "licenses and notices are shipped" || bad "notices missing: $OUT"
fi

echo; echo "passed $((total - fails)) of $total"; exit "$fails"
