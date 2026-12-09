#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
inventory="$repo_root/slots/slots.jsonl"
ssh_dir="$repo_root/artifacts/ssh"
host_key_dir="$ssh_dir/host-keys"
bundle_ssh_dir="$repo_root/environment_bundle/ssh"
shared_dir="$repo_root/artifacts/shared"
shared_runtime_dir="$shared_dir/runtime"
shared_payloads_dir="$shared_dir/payloads"
identity_file="$ssh_dir/id_ed25519"
host_key_file="$host_key_dir/ssh_host_ed25519_key"
known_hosts_file="$ssh_dir/known_hosts"
public_host="${POCENV_PUBLIC_HOST:-}"
public_port="${POCENV_PUBLIC_PORT:-2222}"
bind_host="${POCENV_BIND_HOST:-0.0.0.0}"
ssh_user=pocenv

# Optional apt mirror for building the SSH host image. Empty means the base
# image's default sources. Company/internal mirrors should pass an http:// URL
# (ca-certificates is not installed until after apt runs).
apt_mirror="${DEBIAN_APT_MIRROR:-}"
apt_security_mirror="${DEBIAN_SECURITY_APT_MIRROR:-}"

if [ -z "$public_host" ]; then
  if [ "$bind_host" = "0.0.0.0" ] || [ -z "$bind_host" ] || [ "$bind_host" = "127.0.0.1" ]; then
    public_host=127.0.0.1
  else
    public_host="$bind_host"
  fi
  cat >&2 <<MSG
note: POCENV_PUBLIC_HOST is not set; using $public_host.
      This works when the SDK runs on this same Docker host. If the SDK runs
      in another container or machine, set POCENV_PUBLIC_HOST to an address
      that machine can reach.
MSG
fi
[[ "$public_port" =~ ^[1-9][0-9]*$ ]] && [ "$public_port" -lt 65536 ] || { echo "POCENV_PUBLIC_PORT must be 1..65535" >&2; exit 2; }

host_uid="$(id -u)"
host_gid="$(id -g)"
if [ "$host_uid" -eq 0 ]; then
  # The SSH container always runs as the non-root 'pocenv' user. Map root
  # hosts to 1000 so the bind-mounted slot tree is writable inside the
  # container; chown the generated slot files below.
  export POCENV_UID="${POCENV_UID:-1000}"
  export POCENV_GID="${POCENV_GID:-1000}"
  if [ "$POCENV_UID" -eq 0 ] || [ "$POCENV_GID" -eq 0 ]; then
    echo "POCENV_UID/POCENV_GID cannot be 0; using 1000/1000" >&2
    export POCENV_UID=1000
    export POCENV_GID=1000
  fi
  echo "note: running as root; slot files use POCENV_UID=$POCENV_UID POCENV_GID=$POCENV_GID" >&2
else
  export POCENV_UID="${POCENV_UID:-$host_uid}"
  export POCENV_GID="${POCENV_GID:-$host_gid}"
fi
[[ "$POCENV_UID" =~ ^[1-9][0-9]*$ && "$POCENV_GID" =~ ^[1-9][0-9]*$ ]] || {
  echo "POCENV_UID and POCENV_GID must be positive integers" >&2
  exit 2
}

"$script_dir/check-deps.sh" >/dev/null
"$script_dir/verify-artifacts.sh" >/dev/null
docker compose -f "$repo_root/compose.yaml" down
mkdir -p "$ssh_dir" "$host_key_dir" "$bundle_ssh_dir" "$repo_root/artifacts/slots" \
  "$repo_root/artifacts/evidence" "$repo_root/slots" "$shared_runtime_dir" "$shared_payloads_dir"
# Previous runs mark the recovery archive/manifest read-only. Remove them so
# setup can be re-run without a manual chmod.
rm -f "$shared_dir/recovery-assets.tar.xz" "$shared_dir/recovery-assets.sha256" \
  "$shared_dir/ASSET_SHA256SUMS"

xz -dc "$repo_root/runtime/Image.xz" > "$shared_runtime_dir/Image.tmp"
xz -dc "$repo_root/runtime/rootfs.cpio.xz" > "$shared_runtime_dir/rootfs.cpio.tmp"
mv -f "$shared_runtime_dir/Image.tmp" "$shared_runtime_dir/Image"
mv -f "$shared_runtime_dir/rootfs.cpio.tmp" "$shared_runtime_dir/rootfs.cpio"
chmod 0644 "$shared_runtime_dir/Image" "$shared_runtime_dir/rootfs.cpio"
cp "$repo_root/payloads/vuln_misc.ko" "$shared_payloads_dir/vuln_misc.ko"
chmod 0644 "$shared_payloads_dir/vuln_misc.ko"
(cd "$shared_dir" && sha256sum runtime/Image runtime/rootfs.cpio payloads/vuln_misc.ko > recovery-assets.sha256)
(cd "$shared_dir" && tar -cJf recovery-assets.tar.xz runtime/Image runtime/rootfs.cpio \
  payloads/vuln_misc.ko recovery-assets.sha256)
chmod 0444 "$shared_dir/recovery-assets.tar.xz" "$shared_dir/recovery-assets.sha256"
(cd "$shared_dir" && sha256sum runtime/Image runtime/rootfs.cpio payloads/vuln_misc.ko \
  recovery-assets.tar.xz > ASSET_SHA256SUMS)

if [ ! -s "$identity_file" ]; then
  ssh-keygen -q -t ed25519 -N '' -C pocenv-example -f "$identity_file"
fi
if [ ! -s "$host_key_file" ]; then
  ssh-keygen -q -t ed25519 -N '' -C pocenv-example-host -f "$host_key_file"
fi
ssh-keygen -y -f "$identity_file" | awk '{print $1" "$2}' > "$ssh_dir/authorized_keys"
chmod 0600 "$identity_file" "$ssh_dir/authorized_keys"
chmod 0600 "$host_key_file"
chmod 0644 "$host_key_file.pub"
cp "$identity_file" "$bundle_ssh_dir/id_ed25519"
chmod 0600 "$bundle_ssh_dir/id_ed25519"

for slot_number in 1 2; do
  slot_id="qemu-kasan-slot-$slot_number"
  slot_dir="$repo_root/artifacts/slots/$slot_id"
  rm -rf -- "$slot_dir"
  mkdir -p "$slot_dir/runtime" "$slot_dir/payloads" "$slot_dir/run" \
    "$slot_dir/healthcheck" "$slot_dir/evidence" "$slot_dir/poc_in" \
    "$slot_dir/mod_in" "$slot_dir/mod_src" "$slot_dir/src"
  install -m 0444 "$shared_runtime_dir/Image" "$slot_dir/runtime/Image"
  install -m 0444 "$shared_runtime_dir/rootfs.cpio" "$slot_dir/runtime/rootfs.cpio"
  install -m 0444 "$shared_payloads_dir/vuln_misc.ko" "$slot_dir/payloads/vuln_misc.ko"
  (cd "$slot_dir" && sha256sum --check --strict "$shared_dir/recovery-assets.sha256")
done

if [ "$host_uid" -eq 0 ]; then
  chown -R "$POCENV_UID:$POCENV_GID" "$repo_root/artifacts/slots"
fi

export POCENV_PUBLIC_PORT="$public_port"
export POCENV_BIND_HOST="$bind_host"
export DEBIAN_APT_MIRROR="${DEBIAN_APT_MIRROR:-$apt_mirror}"
export DEBIAN_SECURITY_APT_MIRROR="${DEBIAN_SECURITY_APT_MIRROR:-$apt_security_mirror}"
docker compose -f "$repo_root/compose.yaml" up -d --build --force-recreate

ready=no
for _attempt in $(seq 1 60); do
  if ssh-keyscan -T 2 -p "$public_port" "$public_host" > "$known_hosts_file.tmp" 2>/dev/null && [ -s "$known_hosts_file.tmp" ]; then
    mv -f "$known_hosts_file.tmp" "$known_hosts_file"
    chmod 0600 "$known_hosts_file"
    if ssh -o BatchMode=yes -o ConnectTimeout=2 -o IdentitiesOnly=yes \
      -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$known_hosts_file" \
      -i "$identity_file" -p "$public_port" "$ssh_user@$public_host" -- true; then
      ready=yes
      break
    fi
  fi
  sleep 1
done
if [ "$ready" = yes ]; then
  cp "$known_hosts_file" "$bundle_ssh_dir/known_hosts"
  chmod 0644 "$bundle_ssh_dir/known_hosts"
fi
[ "$ready" = yes ] || { echo "SSH endpoint did not become ready: $public_host:$public_port" >&2; exit 2; }

inventory_tmp="$(mktemp "$repo_root/slots/.slots.jsonl.XXXXXX")"
trap 'rm -f "$inventory_tmp"' EXIT
python3 - "$public_host" "$public_port" "$ssh_user" > "$inventory_tmp" <<'PY'
import json
import sys
host, port, user = sys.argv[1:]
identity = "ssh/id_ed25519"
known_hosts = "ssh/known_hosts"
for number in (1, 2):
    slot_id = f"qemu-kasan-slot-{number}"
    work_dir = f"/srv/pocenv/slots/{slot_id}"
    row = {
        "slot_id": slot_id,
        "transport": {"kind": "ssh"},
        "ssh": {"host": host, "port": int(port), "user": user, "identity_file": identity, "known_hosts_file": known_hosts},
        "workspace": "/srv/pocenv",
        "work_dir": work_dir,
        "artifact_local_dir": f"artifacts/evidence/{slot_id}",
        "build": {"command": f"pocenv-verify --slot {slot_id}", "output_hint": f"{work_dir}/payloads/vuln_misc.ko"},
        "run": {"command": f"pocenv-run --slot {slot_id}", "evidence_hint": f"{work_dir}/run/qemu-serial.log", "poc_in": f"{work_dir}/poc_in"},
        "healthcheck": {"command": f"pocenv-healthcheck --slot {slot_id}"},
        "cleanup": {"command": f"pocenv-cleanup --slot {slot_id}"},
        "logs": {"serial_log": f"{work_dir}/run/qemu-serial.log", "evidence_dir": f"{work_dir}/evidence"},
        "runtime": {
            "kernel_image": f"{work_dir}/runtime/Image",
            "rootfs_template": "/srv/pocenv/shared/runtime/rootfs.cpio",
            "rootfs_cpio": f"{work_dir}/runtime/rootfs.cpio",
        },
        "payloads": {"module_ko": f"{work_dir}/payloads/vuln_misc.ko"},
        "container": {"name": "pocenv-external-linux-host"},
    }
    print(json.dumps(row, ensure_ascii=False, separators=(",", ":")))
PY
mv -f "$inventory_tmp" "$inventory"
trap - EXIT

while IFS= read -r row; do
  selected="$(mktemp)"
  printf '%s\n' "$row" > "$selected"
  "$script_dir/validate-slot.sh" "$selected" >/dev/null
  rm -f "$selected"
done < "$inventory"

if [ -n "${KERNEL_TARBALL:-}" ] || [ -s "$repo_root/artifacts/downloads/linux-6.6.139.tar.xz" ]; then
  "$script_dir/prepare-kbuild.sh"
fi

echo "setup=ok"
echo "ssh_endpoint=$ssh_user@$public_host:$public_port"
echo "public_host=$public_host"
echo "public_port=$public_port"
echo "slot_count=2"
echo "slots=$inventory"
