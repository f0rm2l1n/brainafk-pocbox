#!/usr/bin/env bash
set -euo pipefail

uid="${POCENV_UID:-1000}"
gid="${POCENV_GID:-1000}"
[[ "$uid" =~ ^[1-9][0-9]*$ && "$gid" =~ ^[1-9][0-9]*$ ]] || {
  echo "POCENV_UID and POCENV_GID must be non-zero; setup-devices.sh maps a root host to 1000 automatically" >&2
  exit 2
}
current_gid="$(id -g pocenv)"
current_uid="$(id -u pocenv)"
[ "$current_gid" = "$gid" ] || groupmod --gid "$gid" pocenv
[ "$current_uid" = "$uid" ] || usermod --uid "$uid" --gid "$gid" pocenv

test -s /run/pocenv/input_authorized_keys || { echo "missing SSH authorized key" >&2; exit 2; }
test -s /run/pocenv/host-keys/ssh_host_ed25519_key || { echo "missing SSH host key" >&2; exit 2; }
install -m 0600 -o pocenv -g pocenv /run/pocenv/input_authorized_keys /run/pocenv/authorized_keys
mkdir -p /srv/pocenv/home /srv/pocenv/slots
chown pocenv:pocenv /srv/pocenv/home /srv/pocenv/slots
exec /usr/sbin/sshd -D -e
