#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
  echo "usage: $0 <poc-init-script> <output-rootfs.cpio> [overlay-dir]" >&2
  exit 64
fi

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
poc_init="$1"
output="$2"
overlay_dir="${3:-}"

if [[ ! -f "$poc_init" ]]; then
  echo "PoC init script does not exist: $poc_init" >&2
  exit 66
fi
if [[ -n "$overlay_dir" && ! -d "$overlay_dir" ]]; then
  echo "Overlay directory does not exist: $overlay_dir" >&2
  exit 66
fi

rootfs=""
for candidate in \
  "$runtime_root/rootfs.cpio" \
  "$runtime_root/initramfs.cpio" \
  "$runtime_root/rootfs.cpio.gz" \
  "$runtime_root/initramfs.cpio.gz"; do
  if [[ -f "$candidate" ]]; then
    rootfs="$candidate"
    break
  fi
done
if [[ -z "$rootfs" ]]; then
  echo "No base rootfs/initramfs cpio found under $runtime_root" >&2
  exit 66
fi

output_dir="$(dirname "$output")"
mkdir -p "$output_dir"
output="$(cd "$output_dir" && pwd)/$(basename "$output")"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

case "$rootfs" in
  *.gz) gzip -dc "$rootfs" | (cd "$tmp" && cpio -idmu --quiet) ;;
  *) (cd "$tmp" && cpio -idmu --quiet <"$rootfs") ;;
esac

cp "$poc_init" "$tmp/poc-init"
chmod +x "$tmp/poc-init"

if [[ -n "$overlay_dir" ]]; then
  (cd "$overlay_dir" && tar cf - .) | (cd "$tmp" && tar xf -)
fi

cat >"$tmp/init" <<'INIT'
#!/bin/sh

export PATH=/sbin:/bin:/usr/sbin:/usr/bin
export HOME=/root

mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev
mkdir -p /dev/pts /dev/shm /proc /sys /tmp /run /root
mount -t devpts devpts /dev/pts 2>/dev/null || true
mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sysfs /sys 2>/dev/null || true
mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null || true
mount -t configfs configfs /sys/kernel/config 2>/dev/null || true

ip link set lo up 2>/dev/null || true
ip addr add 127.0.0.1/8 dev lo 2>/dev/null || true
ip -6 addr add ::1/128 dev lo 2>/dev/null || true

if [ -e /proc/sys/kernel/hotplug ]; then
    echo /bin/mdev > /proc/sys/kernel/hotplug
fi
mdev -s 2>/dev/null || true

echo
echo "BrainAFK Linux RxRPC PoC initramfs ready"
if ip addr show dev lo 2>/dev/null | grep -q "127.0.0.1"; then
    echo "BrainAFK RxRPC loopback ready"
else
    echo "BrainAFK RxRPC loopback setup attempted"
fi
echo

/poc-init
status=$?
echo "BrainAFK PoC exit status=${status}"
exec setsid cttyhack /bin/sh
INIT
chmod +x "$tmp/init"

(cd "$tmp" && find . -print0 | cpio --null -o --quiet --format=newc >"$output")
echo "Built PoC initramfs: $output"
