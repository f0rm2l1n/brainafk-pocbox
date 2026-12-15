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

mkdir -p "$work_dir/src" "$work_dir/include" "$work_dir/build" "$work_dir/run" "$work_dir/evidence"

rm -f "$work_dir/build/poc" "$work_dir/build/libcivetweb.so" "$work_dir/Makefile" "$work_dir/run/run.lock" || true
rm -rf "$work_dir/run"/* "$work_dir/evidence"/* "$work_dir/src"/* "$work_dir/include"/* || true

cp "$shared_dir/Makefile" "$work_dir/Makefile"
cp -a "$shared_dir/src/." "$work_dir/src/"
cp -a "$shared_dir/include/." "$work_dir/include/"
install -m 0755 "$shared_dir/build/libcivetweb.so" "$work_dir/build/libcivetweb.so"

echo "cleanup=ok slot=$slot_id"
