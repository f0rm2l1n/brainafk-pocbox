FROM openeuler/openeuler:24.03-lts AS builder

ARG OPENGAUSS_BINARYLIBS_URL
ARG BRAINAFK_DNF_BASEURL
ENV LANG=en_US.utf8 \
    LC_ALL=en_US.utf8

RUN set -eux; \
    if [ -n "${BRAINAFK_DNF_BASEURL:-}" ] && [ -d /etc/yum.repos.d ]; then \
      dnf install -y ca-certificates || true; \
      update-ca-trust || true; \
      sed -ri \
        -e 's|^metalink=|#metalink=|g' \
        -e 's|^mirrorlist=|#mirrorlist=|g' \
        -e "s|^#?baseurl=.*|baseurl=${BRAINAFK_DNF_BASEURL:-}|g" \
        /etc/yum.repos.d/*.repo || true; \
    fi; \
    dnf install -y \
      bison \
      cmake \
      curl \
      diffutils \
      file \
      findutils \
      flex \
      gcc \
      gcc-c++ \
      git \
      glibc-langpack-en \
      gzip \
      hostname \
      java-17-openjdk-devel \
      libaio-devel \
      libcgroup-devel \
      libcurl-devel \
      libedit-devel \
      libxml2-devel \
      lz4-devel \
      make \
      ncurses-devel \
      numactl-devel \
      openblas-devel \
      openssl-devel \
      patch \
      perl \
      procps-ng \
      python3 \
      rsync \
      shadow-utils \
      sudo \
      tar \
      unixODBC-devel \
      which \
      xz \
      zlib-devel && \
    dnf clean all

RUN useradd --create-home --home-dir /home/builder --shell /bin/bash builder && \
    mkdir -p /opt/binarylibs /workspace/code && \
    chown -R builder:builder /opt/binarylibs /workspace

USER builder
WORKDIR /workspace/code
COPY --chown=builder:builder code /workspace/code

RUN \
    curl -fL --retry 5 --retry-delay 5 "${OPENGAUSS_BINARYLIBS_URL}" -o /tmp/binarylibs.tar.gz && \
    tar -xzf /tmp/binarylibs.tar.gz -C /opt/binarylibs --strip-components=1 && \
    rm -f /tmp/binarylibs.tar.gz

RUN bash build/script/build_opengauss.sh --cmake -3rd /opt/binarylibs

FROM openeuler/openeuler:24.03-lts

ARG BRAINAFK_DNF_BASEURL
ARG BRAINAFK_HOST_UID=1000
ARG BRAINAFK_HOST_GID=1000
ENV LANG=en_US.utf8 \
    LC_ALL=en_US.utf8 \
    GAUSSHOME=/opt/opengauss \
    BINARYLIBS_ROOT=/opt/binarylibs \
    OG_DATA_DIR=/var/lib/opengauss/single_node \
    OG_LOG_DIR=/var/log/opengauss \
    OG_PORT=5432 \
    OG_NODENAME=sgnode \
    OG_START_TIMEOUT=60

RUN set -eux; \
    if [ -n "${BRAINAFK_DNF_BASEURL:-}" ] && [ -d /etc/yum.repos.d ]; then \
      dnf install -y ca-certificates || true; \
      update-ca-trust || true; \
      sed -ri \
        -e 's|^metalink=|#metalink=|g' \
        -e 's|^mirrorlist=|#mirrorlist=|g' \
        -e "s|^#?baseurl=.*|baseurl=${BRAINAFK_DNF_BASEURL:-}|g" \
        /etc/yum.repos.d/*.repo || true; \
    fi; \
    dnf install -y \
      coreutils \
      findutils \
      glibc-langpack-en \
      grep \
      gzip \
      hostname \
      libaio \
      net-tools \
      numactl \
      openblas \
      openssl \
      procps-ng \
      sed \
      shadow-utils \
      tar \
      util-linux \
      which && \
    dnf clean all

RUN groupadd --gid "${BRAINAFK_HOST_GID}" builder && \
    useradd --uid "${BRAINAFK_HOST_UID}" --gid builder \
      --create-home --home-dir /home/builder --shell /bin/bash builder && \
    mkdir -p /opt/opengauss /opt/binarylibs /var/lib/opengauss /var/log/opengauss /workspace /artifacts && \
    chown -R builder:builder /var/lib/opengauss /var/log/opengauss /workspace /artifacts

COPY --from=builder /opt/binarylibs /opt/binarylibs
COPY --from=builder /workspace/code/mppdb_temp_install /opt/opengauss
COPY toolchain/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod 755 /usr/local/bin/entrypoint.sh

USER builder
EXPOSE 5432
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["server"]
