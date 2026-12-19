# syntax=docker/dockerfile:1
#
# Rattle toolchain images (unofficial community build; not affiliated with Anthropic).
# Targets: slim, full, dev.   docker build --target slim ...   (scripts/build-image.sh does this)
#
#   slim  compiler + prebuilt standard library; unproved builds only; no Bazel; non-root; <100 MB compressed
#   full  slim + Bazel + a baked proof cache; proofs on by default, work offline; non-root
#   dev   Bazel + the upstream source tree + the compiler; root, like the 0.1.0 image; persistent-cache ready
#
# Inputs: the release archive in the build context (dist/rattle-VERSION-linux-x86_64.tar.gz), verified by SHA-256.
# Everything downloaded during the build is verified: the Bazel binary by SHA-256, the upstream tree by commit.

ARG ALPINE=alpine:3.21@sha256:bc21487101ae47172509130ee1092cc273a831968d64b617776d1f69c81e42ab
ARG UBUNTU=ubuntu:24.04@sha256:b70dd3c4c01054b2d52f59986b17a9b070612a0a8eee1bc8a8dde885bd120e18
ARG VERSION
ARG ARCHIVE_SHA256
ARG COMPILER_SHA256
ARG UPSTREAM_COMMIT
ARG UPSTREAM_REPO=https://github.com/anthropics/rattle
ARG BAZEL_VERSION=9.3.1
ARG BAZEL_SHA256
ARG VCS_REF=unknown
ARG BUILD_DATE=unknown

# ---- archive: the verified toolchain archive ----------------------------------------------------------
FROM ${ALPINE} AS archive
ARG VERSION
ARG ARCHIVE_SHA256
ARG COMPILER_SHA256
COPY dist/rattle-${VERSION}-linux-x86_64.tar.gz /tmp/rattle.tar.gz
RUN echo "${ARCHIVE_SHA256}  /tmp/rattle.tar.gz" | sha256sum -c - \
 && mkdir /opt/rattle \
 && tar -xzf /tmp/rattle.tar.gz -C /opt/rattle --strip-components=1 \
 && rm /tmp/rattle.tar.gz \
 && (cd /opt/rattle && sha256sum -c SHA256SUMS >/dev/null) \
 && echo "${COMPILER_SHA256}  /opt/rattle/rattle/build/rattle" | sha256sum -c -

# ---- bazel: the pinned Bazel binary --------------------------------------------------------------------
FROM ${UBUNTU} AS bazel
ARG BAZEL_VERSION
ARG BAZEL_SHA256
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /usr/local/bin/bazel "https://releases.bazel.build/${BAZEL_VERSION}/release/bazel-${BAZEL_VERSION}-linux-x86_64" \
 && echo "${BAZEL_SHA256}  /usr/local/bin/bazel" | sha256sum -c - \
 && chmod +x /usr/local/bin/bazel

# ---- bazel-env: Ubuntu with Bazel and the toolchain archive ------------------------------------------
FROM ${UBUNTU} AS bazel-env
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates build-essential git python3 unzip zip \
 && rm -rf /var/lib/apt/lists/*
COPY --from=bazel /usr/local/bin/bazel /usr/local/bin/bazel
COPY --from=archive /opt/rattle /opt/rattle

# ---- stdlib: the standard library's code outputs (what an unproved build links against) ------------
FROM bazel-env AS stdlib
RUN cd /opt/rattle/rattle \
 && bazel build --output_groups=code //library/core //library/os //library/access //library/heap //library/global //library/alloc //library/std \
 && for c in core os access heap global alloc std; do \
      mkdir -p /out/std/$c && cp -L "$(bazel info bazel-bin)/library/$c/$c".rt* /out/std/$c/; \
    done \
 && test -f /out/std/std/std.rti && chmod -R a+rX /out

# ---- cli: the wrappers, assembled into a RATTLE_HOME skeleton -----------------------------------------
FROM ${ALPINE} AS cli
COPY docker/cli/rattle-cli.sh /opt/rattle/lib/rattle-cli.sh
COPY docker/cli/rattle-run docker/cli/rattle-build docker/cli/rattle-check /opt/rattle/bin/
COPY --from=archive /opt/rattle/TOOLCHAIN.json /opt/rattle/TOOLCHAIN.json
RUN chmod 0755 /opt/rattle/lib/rattle-cli.sh /opt/rattle/bin/*

# ---- notices: licenses that must travel with every image ------------------------------------------------
FROM ${ALPINE} AS notices
COPY --from=archive /opt/rattle/LICENSE /opt/rattle/NOTICE /opt/rattle/NOTICE.rattle-toolchain /opt/rattle/notices/
COPY --from=archive /opt/rattle/rattle/NOTICE /opt/rattle/notices/rattle-NOTICE
COPY --from=archive /opt/rattle/antt/LICENSE /opt/rattle/notices/antt-LICENSE
COPY --from=archive /opt/rattle/antt/NOTICE.md /opt/rattle/notices/antt-NOTICE.md
COPY --from=archive /opt/rattle/rattle/third_party /opt/rattle/notices/rattle-third_party
COPY --from=archive /opt/rattle/antt/third_party /opt/rattle/notices/antt-third_party

# ---- source: the upstream tree at the pinned commit (dev only) --------------------------------------
FROM ${UBUNTU} AS source
ARG UPSTREAM_REPO
ARG UPSTREAM_COMMIT
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates git && rm -rf /var/lib/apt/lists/*
RUN git init -q /src && cd /src \
 && git remote add origin "${UPSTREAM_REPO}" \
 && git fetch -q --depth 1 origin "${UPSTREAM_COMMIT}" \
 && git checkout -q --detach FETCH_HEAD \
 && test "$(git rev-parse HEAD)" = "${UPSTREAM_COMMIT}" \
 && rm -rf .git

# ---- proofcache: Bazel's content-addressed caches, warmed by proving a program --------------------
FROM bazel-env AS proofcache
COPY --from=cli /opt/rattle/ /opt/rattle/
COPY --from=stdlib /out/std /opt/rattle/lib/std
RUN ln -sf ../rattle/build/rattle /opt/rattle/bin/rattle && echo full > /opt/rattle/VARIANT \
 && mkdir -p /opt/rattle/cache/disk /opt/rattle/cache/repo \
 && printf 'build --disk_cache=/opt/rattle/cache/disk\nbuild --repository_cache=/opt/rattle/cache/repo\n' > /etc/bazel.bazelrc
RUN printf 'fn main() {\n    println!("warm");\n}\n' > /tmp/warm.rs \
 && RATTLE_SAVE_LOCK=/opt/rattle/cache/MODULE.bazel.lock /opt/rattle/bin/rattle-build --proved /tmp/warm.rs -o /tmp/warm.out \
 && test "$(/tmp/warm.out)" = warm
# Trim only the downloaded archives that a fresh build does not read (Bazel touches the ones it uses). Never touch
# repo/contents: Bazel keeps whole fetched repositories there and does not touch their files when it reuses them.
RUN find /opt/rattle/cache/repo/content_addressable -type f -exec touch -d '2000-01-01 00:00:00' {} + \
 && rm -rf /root/.cache/bazel \
 && /opt/rattle/bin/rattle-build --proved /tmp/warm.rs -o /tmp/warm2.out && test "$(/tmp/warm2.out)" = warm \
 && find /opt/rattle/cache/repo/content_addressable -type f ! -newermt '2000-01-02' -delete \
 && rm -rf /root/.cache/bazel \
 && /opt/rattle/bin/rattle-build --proved /tmp/warm.rs -o /tmp/warm3.out && test "$(/tmp/warm3.out)" = warm \
 && chmod -R a+rwX /opt/rattle/cache && rm -rf /root/.cache/bazel /tmp/warm*

# =====================================================================================================
FROM ${ALPINE} AS slim
ARG VERSION
ARG UPSTREAM_COMMIT
ARG VCS_REF
ARG BUILD_DATE
LABEL org.opencontainers.image.title="rattle (slim)" \
      org.opencontainers.image.description="Unofficial community build of the Rattle compiler: unproved builds only, no Bazel. Not affiliated with Anthropic." \
      org.opencontainers.image.url="https://rattle-tools.github.io/rattle-docs/" \
      org.opencontainers.image.source="https://github.com/rattle-tools/rattle-toolchain" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}-slim" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.base.name="docker.io/library/alpine:3.21" \
      io.github.rattle-tools.variant="slim" \
      io.github.rattle-tools.upstream-commit="${UPSTREAM_COMMIT}"
# Security fixes newer than the pinned base digest (trivy found a fixable HIGH in busybox); a deliberate trade against bit-for-bit reproducibility.
RUN apk upgrade --no-cache && adduser -D -u 1000 rattle && mkdir -p /src && chown rattle /src
COPY --from=cli /opt/rattle /opt/rattle
COPY --from=archive /opt/rattle/rattle/build/rattle /opt/rattle/bin/rattle
COPY --from=stdlib /out/std /opt/rattle/lib/std
COPY --from=notices /opt/rattle/notices /opt/rattle/notices
RUN echo slim > /opt/rattle/VARIANT && ln -s /opt/rattle/bin/rattle /usr/local/bin/rattle \
 && for t in run build check; do ln -s /opt/rattle/bin/rattle-$t /usr/local/bin/rattle-$t; done
ENV RATTLE_HOME=/opt/rattle HOME=/home/rattle
USER rattle
WORKDIR /src
CMD ["rattle-run", "--help"]

# =====================================================================================================
FROM ${UBUNTU} AS full
ARG VERSION
ARG UPSTREAM_COMMIT
ARG VCS_REF
ARG BUILD_DATE
LABEL org.opencontainers.image.title="rattle (full)" \
      org.opencontainers.image.description="Unofficial community build of the Rattle toolchain with proof checking and a baked proof cache (works offline). Not affiliated with Anthropic." \
      org.opencontainers.image.url="https://rattle-tools.github.io/rattle-docs/" \
      org.opencontainers.image.source="https://github.com/rattle-tools/rattle-toolchain" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}-full" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.base.name="docker.io/library/ubuntu:24.04" \
      io.github.rattle-tools.variant="full" \
      io.github.rattle-tools.upstream-commit="${UPSTREAM_COMMIT}"
# Security fixes newer than the pinned base digest are applied (a deliberate trade against bit-for-bit reproducibility).
# A C compiler is needed even though no C is built: Bazel's C toolchain auto-configuration refuses to run without one.
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends build-essential ca-certificates \
 && rm -rf /var/lib/apt/lists/*
COPY --from=bazel /usr/local/bin/bazel /usr/local/bin/bazel
COPY --from=archive /opt/rattle /opt/rattle
COPY --from=cli /opt/rattle/lib /opt/rattle/lib
COPY --from=cli /opt/rattle/bin /opt/rattle/bin
COPY --from=stdlib /out/std /opt/rattle/lib/std
COPY --from=proofcache /opt/rattle/cache /opt/rattle/cache
COPY --from=notices /opt/rattle/notices /opt/rattle/notices
COPY --from=proofcache /etc/bazel.bazelrc /etc/bazel.bazelrc
RUN echo full > /opt/rattle/VARIANT && ln -sf ../rattle/build/rattle /opt/rattle/bin/rattle \
 && echo 'common --override_module=rattle=/opt/rattle/rattle' >> /etc/bazel.bazelrc \
 && ln -s /opt/rattle/bin/rattle /usr/local/bin/rattle \
 && for t in run build check; do ln -s /opt/rattle/bin/rattle-$t /usr/local/bin/rattle-$t; done \
 && mkdir -p /src && chown ubuntu:ubuntu /src
ENV RATTLE_HOME=/opt/rattle HOME=/home/ubuntu
USER ubuntu
WORKDIR /src
CMD ["rattle-run", "--help"]

# =====================================================================================================
FROM ${UBUNTU} AS dev
ARG VERSION
ARG UPSTREAM_COMMIT
ARG VCS_REF
ARG BUILD_DATE
LABEL org.opencontainers.image.title="rattle (dev)" \
      org.opencontainers.image.description="Unofficial community build of the Rattle toolchain for development: Bazel, the upstream source tree, the compiler. Not affiliated with Anthropic." \
      org.opencontainers.image.url="https://rattle-tools.github.io/rattle-docs/" \
      org.opencontainers.image.source="https://github.com/rattle-tools/rattle-toolchain" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}-dev" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.base.name="docker.io/library/ubuntu:24.04" \
      io.github.rattle-tools.variant="dev" \
      io.github.rattle-tools.upstream-commit="${UPSTREAM_COMMIT}"
# Security fixes newer than the pinned base digest are applied (a deliberate trade against bit-for-bit reproducibility).
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends ca-certificates build-essential curl git python3 unzip zip \
 && rm -rf /var/lib/apt/lists/*
COPY --from=bazel /usr/local/bin/bazel /usr/local/bin/bazel
# Same layout as the 0.1.0 image: /opt/rattle is the upstream tree, the compiler is /opt/rattle/rattle/build/rattle.
COPY --from=source /src /opt/rattle
COPY --from=archive /opt/rattle/rattle/build/rattle /opt/rattle/rattle/build/rattle
COPY --from=archive /opt/rattle/TOOLCHAIN.json /opt/rattle/TOOLCHAIN.json
COPY --from=cli /opt/rattle/lib /opt/rattle/lib
COPY --from=cli /opt/rattle/bin /opt/rattle/bin
COPY --from=stdlib /out/std /opt/rattle/lib/std
COPY --from=notices /opt/rattle/notices /opt/rattle/notices
# Bazel is configured for the module at /opt/rattle/rattle, with a disk cache that a mounted volume can persist.
RUN printf 'common --override_module=rattle=/opt/rattle/rattle\nbuild --disk_cache=/var/cache/rattle/disk\nbuild --repository_cache=/var/cache/rattle/repo\n' > /etc/bazel.bazelrc \
 && mkdir -p /var/cache/rattle /workspace && chmod 1777 /var/cache/rattle \
 && echo dev > /opt/rattle/VARIANT && ln -s ../rattle/build/rattle /opt/rattle/bin/rattle \
 && ln -s /opt/rattle/bin/rattle /usr/local/bin/rattle \
 && for t in run build check; do ln -s /opt/rattle/bin/rattle-$t /usr/local/bin/rattle-$t; done
ENV RATTLE_HOME=/opt/rattle
WORKDIR /opt/rattle/rattle
CMD ["bash"]
