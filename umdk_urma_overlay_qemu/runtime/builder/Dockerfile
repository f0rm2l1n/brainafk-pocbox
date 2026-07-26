# SPDX-FileCopyrightText: 2026 Zhongjing Security Team
# SPDX-License-Identifier: LicenseRef-Zhongjing-PocBox-Customer-Collaboration-1.0

FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ARG BRAINAFK_APT_UBUNTU
ARG BRAINAFK_APT_UBUNTU_PORTS

RUN set -eux; \
    cp /etc/apt/sources.list.d/ubuntu.sources /tmp/ubuntu.sources.default; \
    use_mirror() { \
        mirror="$1"; \
        cp /tmp/ubuntu.sources.default /etc/apt/sources.list.d/ubuntu.sources; \
        if [ -n "$mirror" ]; then \
            sed -i \
                -e "s|http://ports.ubuntu.com/ubuntu-ports|${mirror}|g" \
                -e "s|http://archive.ubuntu.com/ubuntu|${mirror}|g" \
                -e "s|http://security.ubuntu.com/ubuntu|${mirror}|g" \
                /etc/apt/sources.list.d/ubuntu.sources; \
        fi; \
    }; \
    install_deps() { \
        apt-get update \
        && apt-get install -y --no-install-recommends \
            build-essential \
            ca-certificates \
            cmake \
            git \
            libglib2.0-dev \
            libkeyutils-dev \
            libnl-3-dev \
            libnl-genl-3-dev \
            libssl-dev \
            libsystemd-dev \
            make \
            ninja-build \
            pkg-config \
            python3 \
            zlib1g-dev; \
    }; \
    mirror="${BRAINAFK_APT_UBUNTU_PORTS:-${BRAINAFK_APT_UBUNTU:-}}"; \
    if [ -n "$mirror" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends ca-certificates; \
        update-ca-certificates || true; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    use_mirror "$mirror"; \
    installed=0; \
    for attempt in 1 2 3; do \
        if install_deps; then \
            installed=1; \
            rm -rf /var/lib/apt/lists/* /tmp/ubuntu.sources.default; \
            exit 0; \
        fi; \
        echo "apt install failed on configured mirror ${mirror}, attempt ${attempt}/3"; \
        rm -rf /var/lib/apt/lists/*; \
        sleep 5; \
    done; \
    if [ "$installed" != "1" ]; then \
        echo "configured mirror failed 3 times; failing without fallback"; \
    fi; \
    install_deps; \
    rm -rf /var/lib/apt/lists/* /tmp/ubuntu.sources.default

RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder
USER builder
