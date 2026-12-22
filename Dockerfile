# Multi-platform (linux/amd64, linux/arm64) image of the DTL laser driver
# firmware toolchain: sctg/dtl-laser-driver-toolchain.
#
# The image is built natively on each architecture by
# sctg-development/build-multi-arch-docker-action (no QEMU), with the very
# same scripts as the host archives, so that "CI in Docker" and "developer
# laptop with the archive" run identical compiler and tool versions.
#
# The base image is pinned by digest so that a rebuild of the same commit
# starts from the same Ubuntu 26.04 LTS layers. It is written literally in
# both FROM lines (not through an ARG) because Dependabot only updates
# literal FROM references; keep both digests identical.

# --- Stage 1: build and smoke-test the bundle ---------------------------------
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS builder

# Build prerequisites: C compiler (capstone-sys), curl (rustup-init), python3
# (manifest), xz for the scripts.
# No libusb/libudev development package is required by probe-rs 0.32.
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      build-essential ca-certificates curl python3 xz-utils \
 && rm -rf /var/lib/apt/lists/*

# Version metadata injected by the workflow (the build context has no .git).
ARG BUNDLE_VERSION=0.0.0-dev
ARG GIT_COMMIT=unknown

WORKDIR /src
COPY VERSION LICENSE ./
COPY toolchain/ toolchain/
COPY scripts/ scripts/
COPY env/ env/
COPY docs/bundle-readme.md docs/bundle-readme.md
COPY smoke-test/ smoke-test/

# Same entry points as the host jobs. The scratch directory is removed in the
# same layer so that build caches never reach the image.
RUN GIT_COMMIT="${GIT_COMMIT}" scripts/build-toolchain.sh \
      --prefix /opt/dtl-laser-driver-toolchain \
      --version "${BUNDLE_VERSION}" \
      --work /tmp/toolchain-work \
 && rm -rf /tmp/toolchain-work \
 && scripts/smoke-test.sh /opt/dtl-laser-driver-toolchain

# --- Stage 2: runtime image ----------------------------------------------------
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

ARG BUNDLE_VERSION=0.0.0-dev
LABEL org.opencontainers.image.title="DTL laser driver firmware toolchain" \
      org.opencontainers.image.description="Pinned Rust (thumbv6m-none-eabi), flip-link, probe-rs, cargo-binutils and elf2uf2-rs for the RP2040 of the DTL laser driver" \
      org.opencontainers.image.source="https://github.com/sctg-development/dtl-laser-driver-toolchain" \
      org.opencontainers.image.licenses="MIT AND Apache-2.0 AND 0BSD" \
      org.opencontainers.image.version="${BUNDLE_VERSION}"

# Runtime needs: gcc + libc6-dev because cargo links build scripts and
# proc-macros (e.g. cortex-m-rt-macros, embassy macros) with the host `cc`;
# git for git dependencies; ca-certificates for crates.io over HTTPS.
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      ca-certificates gcc git libc6-dev \
 && rm -rf /var/lib/apt/lists/*

COPY --from=builder /opt/dtl-laser-driver-toolchain /opt/dtl-laser-driver-toolchain

# Equivalent of `. env.sh`, which a non-interactive `docker run` would skip.
ENV DTL_TOOLCHAIN_ROOT=/opt/dtl-laser-driver-toolchain \
    DTL_TOOLCHAIN_VERSION=${BUNDLE_VERSION} \
    PATH=/opt/dtl-laser-driver-toolchain/rust/bin:/opt/dtl-laser-driver-toolchain/tools/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

WORKDIR /work
CMD ["bash"]
