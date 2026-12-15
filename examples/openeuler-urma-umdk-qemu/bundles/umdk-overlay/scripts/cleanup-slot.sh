#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-${1:-}}"
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

slot_id="$(jq -r '.slot_id // empty' "$slot_json")"
work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
shared_dir="$(jq -r '.shared_dir // empty' "$slot_json")"
[ -n "$slot_id" ] && [ -n "$work_dir" ] && [ -n "$shared_dir" ] || {
  echo "slot json missing slot_id, work_dir, or shared_dir" >&2
  exit 2
}

case "$work_dir" in
  /|/tmp|/home|/root) echo "refusing unsafe work_dir: $work_dir" >&2; exit 2 ;;
esac

if command -v pkill >/dev/null 2>&1; then
  pkill -TERM -f "$work_dir/" 2>/dev/null || true
  sleep 0.2
  pkill -KILL -f "$work_dir/" 2>/dev/null || true
fi

mkdir -p "$work_dir/runtime" "$work_dir/modules" "$work_dir/poc_in" \
  "$work_dir/mod_in" "$work_dir/mod_src" "$work_dir/run" "$work_dir/evidence"

rm -f "$work_dir/run/qemu.lock" || true
rm -rf "$work_dir/poc_in"/* "$work_dir/mod_in"/* "$work_dir/mod_src"/* \
  "$work_dir/run"/* "$work_dir/evidence"/* "$work_dir/modules"/* || true

[ -f "$work_dir/runtime/Image" ] || { cp -f "$shared_dir/runtime/Image" "$work_dir/runtime/Image"; chmod 0444 "$work_dir/runtime/Image" 2>/dev/null || true; }
[ -f "$work_dir/runtime/rootfs.cpio" ] || { cp -f "$shared_dir/runtime/rootfs.cpio" "$work_dir/runtime/rootfs.cpio"; chmod 0444 "$work_dir/runtime/rootfs.cpio" 2>/dev/null || true; }

cp -a "$shared_dir/modules/." "$work_dir/modules/"
chmod 0444 "$work_dir/modules/"*.ko 2>/dev/null || true

echo "cleanup=ok slot=$slot_id"
