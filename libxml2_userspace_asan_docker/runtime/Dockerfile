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
    install_deps() { \
        apt-get update \
        && apt-get install -y --no-install-recommends \
            build-essential \
            clang \
            llvm \
            libclang-rt-18-dev \
            autoconf \
            automake \
            libtool \
            pkg-config \
            ca-certificates \
            file \
            git \
            python3; \
    }; \
    for attempt in 1 2 3; do \
        if install_deps; then \
            rm -rf /var/lib/apt/lists/*; \
            exit 0; \
        fi; \
        echo "apt install failed on configured Ubuntu sources, attempt ${attempt}/3"; \
        rm -rf /var/lib/apt/lists/*; \
        sleep 5; \
    done; \
    install_deps; \
    rm -rf /var/lib/apt/lists/*

ENV ASAN_SYMBOLIZER_PATH=/usr/bin/llvm-symbolizer
RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder
USER builder
WORKDIR /workspace/code
CMD ["sleep", "infinity"]
