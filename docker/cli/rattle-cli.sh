#!/bin/sh
# Shared implementation of rattle-run, rattle-build and rattle-check. POSIX sh (works with busybox ash).
# Sourced by the three entry points, which set RATTLE_TOOL to run, build or check.
#
# Everything here uses only compiler behaviour that was verified against the pinned upstream compiler:
#   unproved build : rattle build --unproved [-O3] --crate-name N --output OUT --library-crates ... core=...rti ... N=ROOT,core,std
#   unproved check : rattle mir --crate-name N --output OUT --library-crates ... --interface ...rti ... ROOT   (checks bodies, no link)
#   proved build   : Bazel with upstream's rattle_binary / rattle_library rules (full and dev images only)
# Nothing else is passed to the compiler.

RATTLE_HOME=${RATTLE_HOME:-/opt/rattle}
RATTLE_BIN=$RATTLE_HOME/bin/rattle
BAZEL_MODULE_FLAG="--override_module=rattle=$RATTLE_HOME/rattle"
STD=$RATTLE_HOME/lib/std
LIBCRATES="core os access heap global alloc std"
PROG=rattle-${RATTLE_TOOL:-run}

say()  { printf '%s\n' "$*" >&2; }
note() { [ "${QUIET:-0}" = 1 ] || say "$PROG: $*"; }
die()  { say "$PROG: error: $*"; exit 2; }
fail() { say "$PROG: $*"; exit 1; }

json_get() { sed -n "s/^[[:space:]]*\"$1\": *\"\{0,1\}\([^\",]*\)\"\{0,1\},\{0,1\}$/\1/p" "$RATTLE_HOME/TOOLCHAIN.json" 2>/dev/null | head -1; }
VARIANT=$(cat "$RATTLE_HOME/VARIANT" 2>/dev/null || echo unknown)

usage() {
  cat <<TEXT
usage: $PROG [OPTIONS] INPUT$([ "${RATTLE_TOOL:-run}" = run ] && printf ' [-- PROGRAM_ARGS...]')

INPUT is one of:
  FILE.rt | FILE.rs   a single source file (.rs is the Rust dialect)
  DIR                 a crate: DIR/src/main.rt|rs or DIR/src/lib.rt|rs, with optional specs/ proofs/ lemmas/
  DIR (Bazel)         a Bazel project (MODULE.bazel); proved builds only, needs --target
TEXT
  case ${RATTLE_TOOL:-run} in
    run)   echo "
$PROG builds INPUT and runs it. Its exit status is the program's own once it has been built.
A build or proof failure exits 1." ;;
    build) echo "
$PROG builds INPUT into an executable (default ./NAME; or -o FILE). Exit 1 on a build or proof failure." ;;
    check) echo "
$PROG checks INPUT and leaves no output. Without --proved it type-checks function bodies only (no proofs).
With --proved it discharges every proof obligation. Exit 0 = checked, 1 = rejected." ;;
  esac
  cat <<TEXT

options:
  --proved        check all proofs (Bazel; full and dev images). The build fails if a proof fails. Never falls back.
  --unproved      compile without checking proofs. The result has no theorem behind it.
  --release       optimize (the compiler's -O3)
  --name NAME     crate name (default: from the file or folder name)
  --axiom NAME    allow a logic axiom in a proved build, e.g. Prim.Axiom.lem (repeatable)
  --target LABEL  Bazel label to build, for a Bazel project
$([ "${RATTLE_TOOL:-run}" != check ] && echo "  -o, --output F  where to write the executable")
  -q, --quiet     no status lines (compiler messages are still shown)
  -h, --help      this text
  --version       toolchain version, variant and compiler hash

default mode in this image ($VARIANT): $(default_mode)
exit status: 0 ok, 1 build/proof failure (or the program's own status for run), 2 usage or environment error
TEXT
}

default_mode() { case $VARIANT in full) echo proved ;; *) echo unproved ;; esac; }

version() {
  echo "$PROG (rattle-tools community toolchain) $(json_get version) [image variant: $VARIANT]"
  echo "upstream: anthropics/rattle $(json_get upstream_commit)"
  echo "compiler sha256: $(json_get compiler_sha256)"
  echo "note: the upstream compiler has no --version flag; this reports the toolchain release. Unofficial; not affiliated with Anthropic."
}

safe_name() {
  n=$(printf '%s' "$1" | sed 's/[^A-Za-z0-9_]/_/g')
  case $n in ''|[0-9]*) n=_$n ;; esac
  for lc in $LIBCRATES; do [ "$n" = "$lc" ] && n=${n}_app; done
  printf '%s' "$n"
}

# Give a produced file to the owner of the directory it lives in, when we run as root (bind mounts).
fix_owner() {
  [ "$(id -u)" = 0 ] || return 0
  d=$(dirname -- "$1"); ug=$(stat -c '%u:%g' -- "$d" 2>/dev/null) || return 0
  [ "$ug" = 0:0 ] || chown "$ug" -- "$1" 2>/dev/null || true
}

MODE=""; RELEASE=0; NAME=""; OUT=""; QUIET=${RATTLE_QUIET:-0}; TARGET=""; AXIOMS=""; INPUT=""

# ---- input resolution -------------------------------------------------------------------------------
KIND=""; ROOT=""; CRATE_DIR=""; EXT=rt
resolve_input() {
  if [ -d "$INPUT" ]; then
    CRATE_DIR=$(cd "$INPUT" && pwd)
    for cand in main.rt main.rs; do [ -f "$CRATE_DIR/src/$cand" ] && { ROOT=$CRATE_DIR/src/$cand; KIND=bin; break; }; done
    if [ -z "$ROOT" ]; then for cand in lib.rt lib.rs; do [ -f "$CRATE_DIR/src/$cand" ] && { ROOT=$CRATE_DIR/src/$cand; KIND=lib; break; }; done; fi
    if [ -z "$ROOT" ]; then
      if [ -f "$CRATE_DIR/MODULE.bazel" ]; then KIND=bazel
      else die "$INPUT has none of src/main.rt, src/main.rs, src/lib.rt, src/lib.rs, MODULE.bazel"; fi
    fi
    DEFAULT_NAME=$(basename -- "$CRATE_DIR")
  elif [ -f "$INPUT" ]; then
    ROOT=$(cd "$(dirname -- "$INPUT")" && pwd)/$(basename -- "$INPUT")
    base=$(basename -- "$ROOT")
    DEFAULT_NAME=${base%.*}
    case $DEFAULT_NAME in lib) KIND=lib ;; *) KIND=bin ;; esac
  else
    die "$INPUT is not a file or a folder"
  fi
  case $ROOT in *.rs) EXT=rs ;; *) EXT=rt ;; esac
  # The compiler is given the path as the user typed it, so its messages read naturally.
  if [ -d "$INPUT" ]; then SHOWN=${INPUT%/}/src/$(basename -- "$ROOT"); else SHOWN=$INPUT; fi
  NAME=$(safe_name "${NAME:-$DEFAULT_NAME}")
  [ -n "$MODE" ] || MODE=$(default_mode)
}

# ---- modes ----------------------------------------------------------------------------------------------
banner() {
  if [ "$MODE" = unproved ]; then
    note "mode: UNPROVED. The compiler checks syntax and types but no proof, so no theorem covers the result.$([ "$VARIANT" = slim ] && echo ' (slim image; use the full image with --proved to verify)')"
  else
    note "mode: PROVED. The build fails if any proof obligation is not discharged."
  fi
}

require_unproved_support() {
  [ -x "$RATTLE_BIN" ] || die "no compiler at $RATTLE_BIN"
  [ -f "$STD/std/std.rti" ] || die "no prebuilt standard library at $STD"
}

# compile_unproved OUTFILE|""   (empty = check only, via the mir step)
compile_unproved() {
  out=$1
  [ "$KIND" != bazel ] || die "a Bazel project can only be built with --proved --target LABEL"
  if [ -n "$out" ]; then
    [ "$KIND" = bin ] || die "$INPUT is a library crate (no main): it can be checked, not built into an executable"
    set -- build --unproved
    [ "$RELEASE" = 0 ] || set -- "$@" -O3
    set -- "$@" --crate-name "$NAME" --output "$out" --library-crates "$(echo $LIBCRATES | tr ' ' ',')"
    for c in $LIBCRATES; do set -- "$@" "$c=$STD/$c/$c.rti"; done
    if [ "$KIND" = bin ]; then set -- "$@" "$NAME=$SHOWN,core,std"; fi
  else
    set -- mir --crate-name "$NAME" --output "$WORKTMP/$NAME.mir" --library-crates "$(echo $LIBCRATES | tr ' ' ',')"
    for c in $LIBCRATES; do set -- "$@" --interface "$STD/$c/$c.rti"; done
    set -- "$@" "$SHOWN"
  fi
  "$RATTLE_BIN" "$@"
}

label_path() { # //pkg:name -> pkg/name ; //:name -> name
  p=${1#//}; case $p in :*) printf '%s' "${p#:}" ;; *) printf '%s' "$(printf '%s' "$p" | sed 's/:/\//')" ;; esac
}

make_workspace() { # prints the workspace directory
  ws=$WORKTMP/ws; mkdir -p "$ws/src"
  if [ -n "$CRATE_DIR" ]; then
    # Copy the folders' contents ("/."), not the folders: src/ already exists here, and `cp -R src ws/src` would nest it as ws/src/src.
    for d in src specs proofs lemmas; do
      if [ -d "$CRATE_DIR/$d" ]; then mkdir -p "$ws/$d" && cp -R "$CRATE_DIR/$d/." "$ws/$d/"; fi
    done
  else
    case $KIND in lib) cp "$ROOT" "$ws/src/lib.$EXT" ;; *) cp "$ROOT" "$ws/src/main.$EXT" ;; esac
  fi
  printf 'module(name = "rattle_cli_workspace")\n\nbazel_dep(name = "rattle")\n' > "$ws/MODULE.bazel"
  printf '9.3.1\n' > "$ws/.bazelversion"
  [ -f "$RATTLE_HOME/cache/MODULE.bazel.lock" ] && cp "$RATTLE_HOME/cache/MODULE.bazel.lock" "$ws/MODULE.bazel.lock"
  axioms=""; for a in $AXIOMS; do axioms="$axioms\"$a\", "; done
  if [ "$KIND" = lib ]; then
    printf 'load("@rattle//bazel:rules.bzl", "rattle_library")\n\nrattle_library(\n    name = "%s",\n    deps = ["@rattle//library/std"],\n    axioms = [%s],\n)\n' "$NAME" "$axioms" > "$ws/BUILD.bazel"
  else
    printf 'load("@rattle//bazel:rules.bzl", "rattle_binary")\n\nrattle_binary(\n    name = "%s",\n    deps = ["@rattle//library/std"],\n    axioms = [%s],\n' "$NAME" "$axioms" > "$ws/BUILD.bazel"
    [ "$RELEASE" = 0 ] || printf '    o3 = True,\n' >> "$ws/BUILD.bazel"
    printf ')\n' >> "$ws/BUILD.bazel"
  fi
}

require_bazel() {
  command -v bazel >/dev/null 2>&1 || die "--proved needs Bazel, which the $VARIANT image does not contain. Use the full image: ghcr.io/rattle-tools/rattle:full"
  [ -f "$RATTLE_HOME/rattle/MODULE.bazel" ] || die "no Rattle Bazel module at $RATTLE_HOME/rattle"
}

# compile_proved OUTFILE|""
compile_proved() {
  out=$1
  require_bazel
  if [ "$KIND" = bazel ]; then
    [ -n "$TARGET" ] || die "a Bazel project needs --target LABEL (for example //pkg:name)"
    cd "$CRATE_DIR" || die "cannot enter $CRATE_DIR"
    bazel build "$BAZEL_MODULE_FLAG" $RATTLE_BAZEL_FLAGS "$TARGET" || return $?
    if [ -n "$out" ]; then
      f=$CRATE_DIR/bazel-bin/$(label_path "$TARGET")
      [ -f "$f" ] || die "could not locate the output of $TARGET (expected $f)"
      cp "$f" "$out"
    fi
    return 0
  fi
  make_workspace
  cd "$ws" || die "cannot enter the workspace"
  bazel build "$BAZEL_MODULE_FLAG" $RATTLE_BAZEL_FLAGS "//:$NAME" || { rc=$?; bazel shutdown >/dev/null 2>&1; return $rc; }
  if [ -n "$out" ]; then
    [ "$KIND" = bin ] || die "$INPUT is a library crate: it was proved, but there is no executable"
    [ -f "$ws/bazel-bin/$NAME" ] || die "could not locate the built executable ($ws/bazel-bin/$NAME)"
    cp "$ws/bazel-bin/$NAME" "$out" || die "could not copy the built executable"
    chmod +x "$out"
  fi
  [ -z "${RATTLE_SAVE_LOCK:-}" ] || cp "$ws/MODULE.bazel.lock" "$RATTLE_SAVE_LOCK" 2>/dev/null
  bazel shutdown >/dev/null 2>&1
  return 0
}

ensure_writable() { # dir
  [ -w "$1" ] || die "cannot write to $1. If this is a bind mount owned by another user, run the container with --user \"\$(id -u):\$(id -g)\"."
}

# ---- main ---------------------------------------------------------------------------------------------------
main() {
  while [ $# -gt 0 ]; do
    case $1 in
      --proved) MODE=proved ;;
      --unproved) MODE=unproved ;;
      --release|-O3) RELEASE=1 ;;
      --name) [ $# -ge 2 ] || die "--name needs a value"; NAME=$2; shift ;;
      --axiom) [ $# -ge 2 ] || die "--axiom needs a value"; AXIOMS="$AXIOMS $2"; shift ;;
      --target) [ $# -ge 2 ] || die "--target needs a value"; TARGET=$2; shift ;;
      -o|--output) [ "${RATTLE_TOOL:-run}" != check ] || die "rattle-check writes no output; $1 is not accepted"
                   [ $# -ge 2 ] || die "$1 needs a value"; OUT=$2; shift ;;
      -q|--quiet) QUIET=1 ;;
      -h|--help) usage; exit 0 ;;
      --version) version; exit 0 ;;
      --) shift; break ;;
      -*) die "unknown option $1 (see --help)" ;;
      *)
        if [ -z "$INPUT" ]; then
          INPUT=$1
          # rattle-run: everything after INPUT belongs to the program. build/check keep parsing options.
          if [ "${RATTLE_TOOL:-run}" = run ]; then shift; break; fi
        else
          die "unexpected argument: $1"
        fi
        ;;
    esac
    shift
  done
  [ -n "$INPUT" ] || { usage >&2; exit 2; }
  [ "${1:-}" != -- ] || shift
  if [ "${RATTLE_TOOL:-run}" != run ] && [ $# -gt 0 ]; then die "unexpected argument: $1"; fi
  # From here on "$@" holds the program's own arguments (rattle-run only).

  resolve_input
  if [ "$MODE" = proved ]; then
    [ "$VARIANT" != slim ] || die "--proved is not available in the slim image: it has no Bazel and no proof cache. Use ghcr.io/rattle-tools/rattle:full (or :dev)"
  else
    require_unproved_support
  fi
  WORKTMP=$(mktemp -d "${TMPDIR:-/tmp}/rattle-cli.XXXXXX") || die "cannot create a temporary directory"
  trap 'rm -rf "$WORKTMP"' EXIT INT TERM HUP
  banner
  case ${RATTLE_TOOL:-run} in
    check)
      if [ "$MODE" = proved ]; then compile_proved ""; else compile_unproved ""; fi
      rc=$?
      if [ $rc = 0 ]; then
        if [ "$MODE" = proved ]; then note "OK: every proof obligation was discharged."; else note "OK: no syntax or type errors (proofs were NOT checked)."; fi
        exit 0
      fi
      fail "REJECTED (exit $rc): see the messages above."
      ;;
    build|run)
      if [ "${RATTLE_TOOL}" = build ]; then dest=${OUT:-./$NAME}; else dest=${OUT:-$WORKTMP/$NAME}; fi
      destdir=$(dirname -- "$dest"); [ -d "$destdir" ] || die "output directory $destdir does not exist"
      ensure_writable "$destdir"
      if [ "$MODE" = proved ]; then compile_proved "$dest"; else compile_unproved "$dest"; fi
      rc=$?
      [ $rc = 0 ] || fail "build failed (exit $rc): see the messages above."
      [ -f "$dest" ] || fail "the build reported success but produced no file at $dest"
      if [ -n "$OUT" ] || [ "${RATTLE_TOOL}" = build ]; then fix_owner "$dest"; fi
      if [ "${RATTLE_TOOL}" = build ]; then note "built $dest"; exit 0; fi
      [ -z "$OUT" ] || note "also wrote $OUT"
      "$dest" "$@"
      exit $?
      ;;
  esac
}
