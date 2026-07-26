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
        build-essential \
        clang \
        llvm \
        cmake \
        ninja-build \
        pkg-config \
        libssl-dev \
        libglib2.0-dev \
        libnl-3-dev \
        libnl-genl-3-dev \
        libsystemd-dev \
        libkeyutils-dev \
        ca-certificates \
        file \
        git \
        python3 \
        rpm \
    && rm -rf /var/lib/apt/lists/*

COPY fake_ub/ /opt/brainafk/umdk-fake-ub/
RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder \
    && chown -R builder:builder /opt/brainafk
USER builder
RUN cc -O2 -fPIC -shared -Wall -Wextra \
        -o /opt/brainafk/umdk-fake-ub/libbrainafk_umdk_fake_ub.so \
        /opt/brainafk/umdk-fake-ub/brainafk_umdk_fake_ub.c -ldl \
    && chmod +x /opt/brainafk/umdk-fake-ub/check-fake-ub.sh

ENV ASAN_SYMBOLIZER_PATH=/usr/bin/llvm-symbolizer
WORKDIR /workspace/code
CMD ["sleep", "infinity"]
