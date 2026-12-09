#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-${1:-}}"
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

for cmd in jq gcc make; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "missing required tool: $cmd" >&2; exit 2; }
done

slot_id="$(jq -r '.slot_id // empty' "$slot_json")"
work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
shared_dir="$(jq -r '.shared_dir // empty' "$slot_json")"
[ -n "$slot_id" ] && [ -n "$work_dir" ] && [ -n "$shared_dir" ] || {
  echo "slot json missing slot_id, work_dir, or shared_dir" >&2
  exit 2
}

for path in \
  "$work_dir" \
  "$work_dir/Makefile" \
  "$work_dir/src/civetweb.c" \
  "$work_dir/include/civetweb.h" \
  "$work_dir/build/libcivetweb.so" \
  "$shared_dir/src/civetweb.c" \
  "$shared_dir/build/libcivetweb.so"; do
  test -e "$path" || { echo "missing slot asset: $path" >&2; exit 2; }
done

if [ -f "$work_dir/run/run.lock" ] && command -v flock >/dev/null 2>&1; then
  if ! flock -n "$work_dir/run/run.lock" true 2>/dev/null; then
    echo "slot $slot_id still has active run lock" >&2
    exit 3
  fi
fi

echo "PASSED healthy slot=$slot_id work_dir=$work_dir"
