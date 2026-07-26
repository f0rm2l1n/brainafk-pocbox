FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ARG BRAINAFK_APT_UBUNTU
ARG BRAINAFK_APT_UBUNTU_PORTS

RUN set -eux; \
    ubuntu_mirror="${BRAINAFK_APT_UBUNTU:-}"; \
    ubuntu_ports_mirror="${BRAINAFK_APT_UBUNTU_PORTS:-}"; \
    if [ -n "$ubuntu_mirror" ] || [ -n "$ubuntu_ports_mirror" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends ca-certificates; \
        update-ca-certificates || true; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    if [ -n "$ubuntu_mirror" ]; then \
        sed -i \
            -e "s|http://archive.ubuntu.com/ubuntu|${ubuntu_mirror}|g" \
            -e "s|http://security.ubuntu.com/ubuntu|${ubuntu_mirror}|g" \
            /etc/apt/sources.list.d/ubuntu.sources; \
    fi; \
    if [ -n "$ubuntu_ports_mirror" ]; then \
        sed -i \
            -e "s|http://ports.ubuntu.com/ubuntu-ports|${ubuntu_ports_mirror}|g" \
            /etc/apt/sources.list.d/ubuntu.sources; \
    fi; \
    apt-get update \
    && apt-get install -y --no-install-recommends \
        bc \
        bison \
        build-essential \
        busybox-static \
        cpio \
        dwarves \
        file \
        flex \
        kmod \
        libelf-dev \
        libssl-dev \
        python3 \
        qemu-system-x86 \
        rsync \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder
USER builder
WORKDIR /work
