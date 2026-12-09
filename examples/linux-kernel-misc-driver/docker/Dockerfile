ARG DEBIAN_BASE_IMAGE=debian:bookworm-slim
FROM ${DEBIAN_BASE_IMAGE}

# Debian apt mirror selection. Leave both empty to use the base image's default
# sources (works when the build host can reach deb.debian.org or runs the build
# through a transparent proxy). When an internal/company mirror is required,
# pass both URLs via compose build args; note that the container runs BEFORE
# ca-certificates is installed, so use an http:// URL (Debian packages are
# signed, http is safe) or a mirror trusted by the base image.
ARG DEBIAN_APT_MIRROR=""
ARG DEBIAN_SECURITY_APT_MIRROR=""
RUN if [ -n "$DEBIAN_APT_MIRROR" ]; then \
      security_mirror="${DEBIAN_SECURITY_APT_MIRROR:-$DEBIAN_APT_MIRROR}"; \
      printf '%s\n' \
        'Types: deb' \
        "URIs: $DEBIAN_APT_MIRROR" \
        'Suites: bookworm bookworm-updates' \
        'Components: main' \
        'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg' \
        '' \
        'Types: deb' \
        "URIs: $security_mirror" \
        'Suites: bookworm-security' \
        'Components: main' \
        'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg' \
        > /etc/apt/sources.list.d/debian.sources; \
    fi \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
       bash bc binutils-aarch64-linux-gnu bison ca-certificates coreutils cpio file flex gcc \
       gcc-aarch64-linux-gnu grep jq libc6-dev-arm64-cross libelf-dev libssl-dev make \
       openssh-server procps qemu-system-arm tar util-linux xz-utils \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /srv/pocenv/home /srv/pocenv/slots \
    && useradd --home-dir /srv/pocenv/home --shell /bin/bash pocenv \
    && mkdir -p /run/sshd /run/pocenv /usr/local/lib/pocenv

COPY remote/ /usr/local/lib/pocenv/
COPY pocenv-entrypoint.sh /usr/local/sbin/pocenv-entrypoint
RUN chmod 0755 /usr/local/sbin/pocenv-entrypoint /usr/local/lib/pocenv/* \
    && for command_name in verify run healthcheck cleanup; do \
         ln -s "/usr/local/lib/pocenv/pocenv-slot-common.sh" "/usr/local/lib/pocenv/slot-common.sh" 2>/dev/null || true; \
         ln -s "/usr/local/lib/pocenv/pocenv-${command_name}" "/usr/local/bin/pocenv-${command_name}"; \
       done \
    && printf '%s\n' \
       'HostKey /run/pocenv/host-keys/ssh_host_ed25519_key' \
       'PasswordAuthentication no' \
       'KbdInteractiveAuthentication no' \
       'PermitRootLogin no' \
       'PubkeyAuthentication yes' \
       'AllowUsers pocenv' \
       'AuthorizedKeysFile /run/pocenv/authorized_keys' \
       'StrictModes no' \
       > /etc/ssh/sshd_config.d/pocenv.conf

EXPOSE 22
ENTRYPOINT ["/usr/local/sbin/pocenv-entrypoint"]
