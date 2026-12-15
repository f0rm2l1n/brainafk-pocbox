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

# Only check irrecoverable read-only baseline, SDK, and writable slot root;
# recoverable work_dir files are healed by cleanup_on_release / activate_on_lease.
for path in \
  "$shared_dir/runtime/Image" \
  "$shared_dir/runtime/rootfs.cpio" \
  "$shared_dir/modules/ubcore.ko" \
  "$shared_dir/modules/uburma.ko" \
  "$shared_dir/modules/urma_sim.ko" \
  "$sdk_dir/kernel-build/Module.symvers" \
  "$sdk_dir/kernel-source/Makefile" \
  "$shared_dir/scripts/build-poc-initramfs.sh"; do
  test -e "$path" || { echo "missing baseline asset: $path" >&2; exit 2; }
done

mkdir -p "$work_dir" 2>/dev/null || true
test -d "$work_dir" && test -w "$work_dir" || {
  echo "slot work_dir is not writable: $work_dir" >&2
  exit 2
}

echo "PASSED healthy slot=$slot_id work_dir=$work_dir"
