#!/usr/bin/env bash
# 0.2.0 images configure Bazel themselves (/etc/bazel.bazelrc); this keeps 0.1.0 images working too.
set -euo pipefail
if [ ! -f /etc/bazel.bazelrc ]; then
  line="common --override_module=rattle=/opt/rattle/rattle"
  grep -qxF "$line" "$HOME/.bazelrc" 2>/dev/null || echo "$line" >> "$HOME/.bazelrc"
fi
bazel --version
echo "Try: cd examples/hello-world && bazel build //... && bazel-bin/hello"
