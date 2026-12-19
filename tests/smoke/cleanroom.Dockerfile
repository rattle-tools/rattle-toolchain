# A clean consumer environment: no Rattle source tree, no bootstrap directory.
# The toolchain archive is mounted at run time (see tests/smoke/cleanroom.sh).
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl git python3 unzip zip \
    && rm -rf /var/lib/apt/lists/*
ARG BAZEL_VERSION=9.3.1
RUN curl -fsSL "https://releases.bazel.build/${BAZEL_VERSION}/release/bazel-${BAZEL_VERSION}-linux-x86_64" \
      -o /usr/local/bin/bazel && chmod +x /usr/local/bin/bazel
RUN useradd -m dev && mkdir -p /home/dev/.cache && chown dev:dev /home/dev/.cache
USER dev
WORKDIR /home/dev
