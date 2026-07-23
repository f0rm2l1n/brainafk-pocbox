#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 ]]; then
  echo "usage: $0 <poc-init-script> <output-rootfs.cpio> [interactive|batch]" >&2
  exit 64
fi

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
poc_init="$1"
output="$2"
exit_mode="${3:-interactive}"

case "$exit_mode" in
  interactive|batch) ;;
  *)
    echo "unsupported exit mode: $exit_mode" >&2
    exit 64
    ;;
esac

if [[ ! -f "$poc_init" ]]; then
  echo "PoC init script does not exist: $poc_init" >&2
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
if [[ ! -d "$runtime_root/modules" ]]; then
  echo "No runtime modules directory found under $runtime_root" >&2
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

mkdir -p "$tmp/lib/modules" "$tmp/scripts"
rm -f "$tmp/lib/modules/"*.ko
find "$runtime_root/modules" -maxdepth 1 -type f -name '*.ko' -exec cp {} "$tmp/lib/modules/" \;

if [[ -f "$runtime_root/artifacts/module-load-order.txt" ]]; then
  cp "$runtime_root/artifacts/module-load-order.txt" "$tmp/scripts/module-load-order.txt"
else
  cat >"$tmp/scripts/module-load-order.txt" <<'ORDER'
ummu-core.ko
ubfi.ko
hisi_ubus.ko
ubus.ko
ubase.ko
obmm.ko
cdma.ko
ubdevshm.ko
ubmempfd.ko
ubcore.ko
uburma.ko
ubagg.ko
udma.ko
ipourma.ko
sentry_msg_helper.ko
sentry_reporter.ko
sentry_remote_reporter.ko
sentry_urma_comm.ko
urma_sim.ko
ORDER
fi

cp "$poc_init" "$tmp/poc-init"
chmod +x "$tmp/poc-init"

cat >"$tmp/init" <<'INIT'
#!/bin/sh

export PATH=/sbin:/bin:/usr/sbin:/usr/bin
export HOME=/root

exit_mode="__BRAINAFK_EXIT_MODE__"

mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev
mkdir -p /dev/pts /dev/shm /proc /sys /tmp /run /lib/modules
mount -t devpts devpts /dev/pts 2>/dev/null || true
mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sysfs /sys 2>/dev/null || true
mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null || true

if [ -e /proc/sys/kernel/hotplug ]; then
    echo /sbin/mdev > /proc/sys/kernel/hotplug
fi
mdev -s 2>/dev/null || true

echo
echo "BrainAFK URMA PoC initramfs ready"
echo

if [ -f /scripts/module-load-order.txt ]; then
    while IFS= read -r mod || [ -n "$mod" ]; do
        [ -n "$mod" ] || continue
        mod="${mod%.ko}"
        if [ -f "/lib/modules/${mod}.ko" ]; then
            echo "[*] insmod /lib/modules/${mod}.ko"
            insmod "/lib/modules/${mod}.ko" || true
        else
            echo "[!] missing /lib/modules/${mod}.ko"
        fi
    done </scripts/module-load-order.txt
fi

mdev -s 2>/dev/null || true

if [ -x /scripts/check-urma-env.sh ]; then
    /scripts/check-urma-env.sh || true
fi

/poc-init
status=$?
echo "BrainAFK PoC exit status=${status}"
if [ "$exit_mode" = "batch" ]; then
    sync
    poweroff -f 2>/dev/null || reboot -f 2>/dev/null || halt -f 2>/dev/null || exit "$status"
    sleep 2
    exit "$status"
fi
exec setsid cttyhack /bin/sh
INIT
sed -i "s/__BRAINAFK_EXIT_MODE__/${exit_mode}/" "$tmp/init"
chmod +x "$tmp/init"

(cd "$tmp" && find . -print0 | cpio --null -o --quiet --format=newc >"$output")

module_count="$(find "$tmp/lib/modules" -maxdepth 1 -type f -name '*.ko' | wc -l | tr -d ' ')"
echo "Built PoC initramfs: $output"
echo "Copied runtime modules: $module_count"
