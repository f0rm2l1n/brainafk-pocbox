FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ARG BRAINAFK_APT_UBUNTU
ARG BRAINAFK_APT_UBUNTU_PORTS

RUN set -eux; \
    cp /etc/apt/sources.list.d/ubuntu.sources /tmp/ubuntu.sources.default; \
    use_mirror() { \
        archive_mirror="$1"; \
        ports_mirror="$2"; \
        cp /tmp/ubuntu.sources.default /etc/apt/sources.list.d/ubuntu.sources; \
        sed -i '/^Types: deb$/a Architectures: amd64' \
            /etc/apt/sources.list.d/ubuntu.sources; \
        if [ -n "$archive_mirror" ]; then \
            sed -i \
                -e "s|http://archive.ubuntu.com/ubuntu|${archive_mirror}|g" \
                -e "s|http://security.ubuntu.com/ubuntu|${archive_mirror}|g" \
                /etc/apt/sources.list.d/ubuntu.sources; \
        fi; \
        printf '%s\n' \
        'Types: deb' \
        'Architectures: arm64' \
        "URIs: ${ports_mirror:-http://ports.ubuntu.com/ubuntu-ports/}" \
        'Suites: noble noble-updates noble-backports' \
        'Components: main universe restricted multiverse' \
        'Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg' \
        '' \
        'Types: deb' \
        'Architectures: arm64' \
        "URIs: ${ports_mirror:-http://ports.ubuntu.com/ubuntu-ports/}" \
        'Suites: noble-security' \
        'Components: main universe restricted multiverse' \
        'Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg' \
        > /etc/apt/sources.list.d/ubuntu-ports.sources; \
    }; \
    install_deps() { \
        apt-get update \
        && apt-get install -y --no-install-recommends \
        bc \
        bison \
        build-essential \
        ca-certificates \
        cmake \
        cpio \
        flex \
        gcc-aarch64-linux-gnu \
        g++-aarch64-linux-gnu \
        git \
        kmod \
        libglib2.0-dev \
        libkeyutils-dev \
        libelf-dev \
        libc6:arm64 \
        libc6-dev:arm64 \
        libgcc-s1:arm64 \
        libglib2.0-0t64:arm64 \
        libkeyutils1:arm64 \
        libnl-3-200:arm64 \
        libnl-3-dev \
        libnl-3-dev:arm64 \
        libnl-genl-3-200:arm64 \
        libnl-genl-3-dev \
        libnl-genl-3-dev:arm64 \
        libssl3t64:arm64 \
        libstdc++6:arm64 \
        libsystemd0:arm64 \
        libssl-dev \
        libsystemd-dev \
        make \
        ninja-build \
        pkg-config \
        python3 \
        rsync \
        zlib1g-dev \
        xz-utils; \
    }; \
    archive_mirror="${BRAINAFK_APT_UBUNTU:-}"; \
    ports_mirror="${BRAINAFK_APT_UBUNTU_PORTS:-}"; \
    if [ -n "$archive_mirror" ] || [ -n "$ports_mirror" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends ca-certificates; \
        update-ca-certificates || true; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    dpkg --add-architecture arm64; \
    use_mirror "$archive_mirror" "$ports_mirror"; \
    installed=0; \
    for attempt in 1 2 3; do \
        if install_deps; then \
            installed=1; \
            break; \
        fi; \
        echo "apt install failed on configured mirror, attempt ${attempt}/3"; \
        rm -rf /var/lib/apt/lists/*; \
        sleep 5; \
    done; \
    if [ "$installed" != "1" ]; then \
        install_deps; \
    fi; \
    rm -rf /var/lib/apt/lists/* /tmp/ubuntu.sources.default; \
    ln -sf /usr/bin/aarch64-linux-gnu-ld.gold /usr/bin/ld.gold \
    && ln -sf /usr/bin/aarch64-linux-gnu-ld.bfd /usr/bin/ld.bfd \
    && rm -rf /var/lib/apt/lists/*

RUN ln -sf /usr/lib/x86_64-linux-gnu/libc.so /usr/lib/libc.so

RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder
USER builder
