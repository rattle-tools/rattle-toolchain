#!/usr/bin/env bash
# Points `bazel_dep(name = "rattle")` at the toolchain inside the image, for 0.1.0 and later layouts.
set -euo pipefail
if [ ! -f /etc/bazel.bazelrc ]; then
  line="common --override_module=rattle=/opt/rattle/rattle"
  grep -qxF "$line" "$HOME/.bazelrc" 2>/dev/null || echo "$line" >> "$HOME/.bazelrc"
fi
bazel --version
echo "Try: cd examples/hello-world && bazel build //... && bazel-bin/hello"
