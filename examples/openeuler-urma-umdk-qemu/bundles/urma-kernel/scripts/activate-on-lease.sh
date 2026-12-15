#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-${1:-}}"
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
shared_dir="$(jq -r '.shared_dir // empty' "$slot_json")"
[ -n "$work_dir" ] && [ -n "$shared_dir" ] || {
  echo "missing work_dir or shared_dir in slot json" >&2
  exit 2
}

mkdir -p "$work_dir/runtime" "$work_dir/modules" "$work_dir/poc_in" \
  "$work_dir/mod_in" "$work_dir/mod_src" "$work_dir/run" "$work_dir/evidence"

# Self-heal missing runtime/module baseline in work_dir from read-only shared_dir
[ -f "$work_dir/runtime/Image" ] || { cp -f "$shared_dir/runtime/Image" "$work_dir/runtime/Image"; chmod 0444 "$work_dir/runtime/Image" 2>/dev/null || true; }
[ -f "$work_dir/runtime/rootfs.cpio" ] || { cp -f "$shared_dir/runtime/rootfs.cpio" "$work_dir/runtime/rootfs.cpio"; chmod 0444 "$work_dir/runtime/rootfs.cpio" 2>/dev/null || true; }
if [ ! -f "$work_dir/modules/ubcore.ko" ] || [ ! -f "$work_dir/modules/uburma.ko" ] || [ ! -f "$work_dir/modules/urma_sim.ko" ]; then
  cp -a "$shared_dir/modules/." "$work_dir/modules/"
  chmod 0444 "$work_dir/modules/"*.ko 2>/dev/null || true
fi

# Clear stale unlocked qemu.lock if left behind
if [ -f "$work_dir/run/qemu.lock" ] && command -v flock >/dev/null 2>&1; then
  if flock -n "$work_dir/run/qemu.lock" true 2>/dev/null; then
    rm -f "$work_dir/run/qemu.lock" || true
  fi
fi

echo "activate=ok work_dir=$work_dir"
