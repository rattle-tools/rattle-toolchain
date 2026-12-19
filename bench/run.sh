#!/usr/bin/env bash
# Benchmarks image variants on the same workloads. Measures; never estimates. Output: Markdown on stdout, raw lines on stderr.
# Usage: bench/run.sh LABEL=IMAGE:KIND ...      KIND: cli (0.2.0 wrappers) | clinp (wrappers, proved run not measured) | legacy (0.1.0: Bazel only) | ref (reference rattle-run)
# Example: bench/run.sh "0.1.0=ghcr.io/rattle-tools/rattle:0.1.0:legacy" "0.2.0 slim=rattle:0.2.0-slim-local:cli"
# Methodology (also printed in the report):
#   compressed size  bytes of `docker save | gzip` (what a pull transfers, within a few percent; the registry manifest's layer sizes are the exact figure)
#   uncompressed     `du -xsm /` inside the image
#   start            wall time of `docker run --rm IMAGE true`, median of 7, from the host
#   unproved cold    fresh container per run, `rattle-run hello.rs`, median of 5, from the host (includes container start)
#   unproved warm    inside one container, mean of 20 consecutive compiles (no container start)
#   peak RSS         GNU/busybox `time -v` maximum resident set size of one unproved compile
#   proved cold      fresh container, first proved build of hello.rs (single run: it can take minutes)
#   proved warm      second proved build in the same container
#   proved peak mem  the container's cgroup memory.peak after the cold run (includes page cache, so it is an upper bound)
set -u
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
printf 'fn main() {\n    println!("Hello from Rattle!");\n}\n' > "$W/hello.rs"
chmod 755 "$W"
ms() { echo $(( ($2 - $1) / 1000000 )); }
now() { date +%s%N; }
median() { sort -n | awk '{a[NR]=$1} END {print a[int((NR+1)/2)]}'; }
pull() { docker image inspect "$1" >/dev/null 2>&1 || docker pull -q "$1" >/dev/null 2>&1; }

row() { # label image kind
  local label=$1 image=$2 kind=$3
  if ! pull "$image"; then echo "| $label | image not available |" >&2; echo "| $label | n/a: could not pull \`$image\` |" ; return; fi
  local compressed uncompressed start cold warm rss pc pw pm
  compressed=$(docker save "$image" | gzip -6 | wc -c | awk '{printf "%.0f", $1/1048576}')
  uncompressed=$(docker run --rm --entrypoint sh "$image" -c 'du -xsm / 2>/dev/null | cut -f1' 2>/dev/null)
  start=$(for _ in 1 2 3 4 5 6 7; do s=$(now); docker run --rm --entrypoint true "$image" >/dev/null 2>&1 || docker run --rm --entrypoint /bin/true "$image" >/dev/null 2>&1; e=$(now); ms "$s" "$e"; done | median)
  # Peak RSS: busybox `time -v` where the image has it (alpine), else the host's GNU time mounted read-only (works on glibc images).
  local timecmd="" mount=(-v "$W":/src -w /src)
  if docker run --rm --entrypoint sh "$image" -c 'busybox time -v true' >/dev/null 2>&1; then timecmd="busybox time"
  else
    mount+=(-v /usr/bin/time:/usr/bin/time:ro)
    if docker run --rm "${mount[@]}" --entrypoint /usr/bin/time "$image" -v true >/dev/null 2>&1; then timecmd="/usr/bin/time"; fi
  fi
  case $kind in
    cli|clinp) compile="rattle-run -q --unproved hello.rs" ; proved="rattle-run -q --proved hello.rs" ;;
    ref) compile="rattle-run hello.rs" ; proved="rattle-run --proved hello.rs" ;;
    legacy) compile="" ; proved="" ;;
  esac
  if [ -n "$compile" ]; then
    cold=$(for _ in 1 2 3 4 5; do s=$(now); docker run --rm "${mount[@]}" "$image" sh -c "$compile" >/dev/null 2>&1; e=$(now); ms "$s" "$e"; done | median)
    warm=$(docker run --rm "${mount[@]}" "$image" sh -c "${timecmd:-busybox time} -f %e sh -c 'i=0; while [ \$i -lt 20 ]; do $compile >/dev/null 2>&1; i=\$((i+1)); done' 2>&1 | tail -1" | awk '{printf "%.0f", $1*1000/20}')
    if [ -n "$timecmd" ]; then
      rss=$(docker run --rm "${mount[@]}" "$image" sh -c "$timecmd -v $compile 2>&1 | grep 'Maximum resident' | tail -1" | awk '{printf "%.0f", $NF/1024}')
    else rss="n/a (no time tool)"; fi
  else cold="n/a"; warm="n/a"; rss="n/a"; fi
  case "$kind:$image" in
    cli:*slim*|ref:*slim*) pc="n/a (no proofs)"; pw="n/a"; pm="n/a" ;;
    clinp:*) pc="not measured (cold cache: same workload as 0.1.0)"; pw="-"; pm="-" ;;
    ref:*) pc="not measured"; pw="not measured"; pm="not measured" ;;
    cli:*)
      out=$(docker run --rm "${mount[@]}" "$image" sh -c "s=\$(date +%s); $proved >/dev/null 2>&1; rc1=\$?; m=\$(date +%s); $proved >/dev/null 2>&1; rc2=\$?; e=\$(date +%s); echo \"\$rc1 \$((m-s)) \$rc2 \$((e-m)) \$(cat /sys/fs/cgroup/memory.peak)\"")
      set -- $out; if [ "${1:-x}" = 0 ] && [ "${3:-x}" = 0 ]; then pc="$2 s"; pw="$4 s"; pm=$(awk -v b="$5" 'BEGIN {printf "%.1f GiB", b/1073741824}'); else pc="failed (rc $1/$3)"; pw="-"; pm="-"; fi ;;
    legacy:*)
      out=$(docker run --rm "${mount[@]}" "$image" bash -c '
        W=$(mktemp -d); cd $W; mkdir src; cp /src/hello.rs src/main.rs
        printf "module(name = \"single_file\")\nbazel_dep(name = \"rattle\")\n" > MODULE.bazel; echo 9.3.1 > .bazelversion
        printf "load(\"@rattle//bazel:rules.bzl\", \"rattle_binary\")\nrattle_binary(name = \"app\", deps = [\"@rattle//library/std\"])\n" > BUILD.bazel
        echo "common --override_module=rattle=/opt/rattle/rattle" >> ~/.bazelrc
        s=$(date +%s); bazel build //:app >/dev/null 2>&1; rc1=$?; m=$(date +%s); bazel build //:app >/dev/null 2>&1; rc2=$?; e=$(date +%s)
        echo "$rc1 $((m-s)) $rc2 $((e-m)) $(cat /sys/fs/cgroup/memory.peak)"')
      set -- $out; if [ "${1:-x}" = 0 ] && [ "${3:-x}" = 0 ]; then pc="$2 s"; pw="$4 s"; pm=$(awk -v b="$5" 'BEGIN {printf "%.1f GiB", b/1073741824}'); else pc="failed"; pw="-"; pm="-"; fi ;;
  esac
  echo "| $label | ${compressed} MB | ${uncompressed} MB | ${start} ms | ${cold:-n/a} ms | ${warm:-n/a} ms | ${rss:-n/a} MB | $pc | $pw | $pm |"
}

echo "| image | compressed | uncompressed | container start | unproved cold | unproved warm | peak RSS (unproved) | proved cold | proved warm | proved peak memory |"
echo "|---|---|---|---|---|---|---|---|---|---|"
for spec in "$@"; do
  label=${spec%%=*}; rest=${spec#*=}; kind=${rest##*:}; image=${rest%:*}
  row "$label" "$image" "$kind"
done
