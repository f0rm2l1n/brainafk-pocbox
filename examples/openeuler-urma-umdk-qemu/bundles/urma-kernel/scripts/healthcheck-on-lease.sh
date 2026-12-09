#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-${1:-}}"
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

for cmd in jq qemu-system-aarch64 aarch64-linux-gnu-gcc make cpio; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "missing required tool: $cmd" >&2; exit 2; }
done

slot_id="$(jq -r '.slot_id // empty' "$slot_json")"
work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
shared_dir="$(jq -r '.shared_dir // empty' "$slot_json")"
sdk_dir="$(jq -r '.sdk_dir // empty' "$slot_json")"
[ -n "$slot_id" ] && [ -n "$work_dir" ] && [ -n "$shared_dir" ] && [ -n "$sdk_dir" ] || {
  echo "slot json missing required fields (slot_id/work_dir/shared_dir/sdk_dir)" >&2
  exit 2
}

for path in \
  "$work_dir/runtime/Image" \
  "$work_dir/runtime/rootfs.cpio" \
  "$work_dir/modules/ubcore.ko" \
  "$work_dir/modules/uburma.ko" \
  "$work_dir/modules/urma_sim.ko" \
  "$sdk_dir/kernel-build/Module.symvers" \
  "$sdk_dir/kernel-source/Makefile" \
  "$shared_dir/scripts/build-poc-initramfs.sh"; do
  test -e "$path" || { echo "missing slot asset: $path" >&2; exit 2; }
done

if [ -f "$work_dir/run/qemu.lock" ] && command -v flock >/dev/null 2>&1; then
  if ! flock -n "$work_dir/run/qemu.lock" true 2>/dev/null; then
    echo "slot $slot_id still has active qemu lock" >&2
    exit 3
  fi
fi

echo "PASSED healthy slot=$slot_id work_dir=$work_dir"
