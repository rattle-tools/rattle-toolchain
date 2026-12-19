# syntax=docker/dockerfile:1
#
# Rattle toolchain image, built from the versioned toolchain archive (no bootstrap).
# Build with scripts/build-image.sh, which creates the archive first if needed.
#
#   docker build --build-arg VERSION=0.1.1 --build-arg ARCHIVE_SHA256=<sha256> -t rattle:dev .
#
# The archive must be in the build context at dist/rattle-${VERSION}-linux-x86_64.tar.gz.

FROM ubuntu:24.04

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG VERSION
ARG ARCHIVE_SHA256
ARG UPSTREAM_COMMIT
ARG BAZEL_VERSION=9.3.1
ARG BAZEL_SHA256=
ARG VCS_REF=unknown
ARG BUILD_DATE=unknown

LABEL org.opencontainers.image.title="rattle" \
      org.opencontainers.image.description="Unofficial community build of the Rattle toolchain (not affiliated with Anthropic)" \
      org.opencontainers.image.url="https://github.com/rattle-tools/rattle-toolchain" \
      org.opencontainers.image.source="https://github.com/rattle-tools/rattle-toolchain" \
      org.opencontainers.image.documentation="https://github.com/rattle-tools/rattle-toolchain#readme" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.base.name="docker.io/library/ubuntu:24.04" \
      io.github.rattle-tools.upstream="https://github.com/anthropics/rattle" \
      io.github.rattle-tools.upstream-commit="${UPSTREAM_COMMIT}"

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl git python3 unzip zip \
 && rm -rf /var/lib/apt/lists/*

# Bazel, verified against its published checksum.
RUN curl -fsSL -o /usr/local/bin/bazel \
      "https://releases.bazel.build/${BAZEL_VERSION}/release/bazel-${BAZEL_VERSION}-linux-x86_64" \
 && curl -fsSL -o /tmp/bazel.sha256 \
      "https://releases.bazel.build/${BAZEL_VERSION}/release/bazel-${BAZEL_VERSION}-linux-x86_64.sha256" \
 && echo "$(cut -d' ' -f1 /tmp/bazel.sha256)  /usr/local/bin/bazel" | sha256sum -c - \
 && { [ -z "${BAZEL_SHA256}" ] || echo "${BAZEL_SHA256}  /usr/local/bin/bazel" | sha256sum -c -; } \
 && chmod +x /usr/local/bin/bazel && rm /tmp/bazel.sha256

# The toolchain archive, verified before extraction.
COPY dist/rattle-${VERSION}-linux-x86_64.tar.gz /tmp/rattle.tar.gz
RUN echo "${ARCHIVE_SHA256}  /tmp/rattle.tar.gz" | sha256sum -c - \
 && mkdir /opt/rattle \
 && tar -xzf /tmp/rattle.tar.gz -C /opt/rattle --strip-components=1 \
 && rm /tmp/rattle.tar.gz \
 && (cd /opt/rattle && sha256sum --quiet -c SHA256SUMS) \
 && ln -s /opt/rattle/bin/rattle /usr/local/bin/rattle \
 && sed "s|@RATTLE_HOME@|/opt/rattle|" /opt/rattle/share/rattle.bazelrc.template > /etc/bazel.bazelrc

ENV RATTLE_HOME=/opt/rattle

# Independent projects are mounted here: docker run -v "$PWD":/workspace ...
WORKDIR /workspace
CMD ["bash"]
