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

mkdir -p "$work_dir/src" "$work_dir/include" "$work_dir/build" "$work_dir/run" "$work_dir/evidence"

# Self-heal missing baseline files in work_dir from read-only shared_dir
[ -f "$work_dir/Makefile" ] || cp "$shared_dir/Makefile" "$work_dir/Makefile"
[ -f "$work_dir/src/civetweb.c" ] || cp -a "$shared_dir/src/." "$work_dir/src/"
[ -f "$work_dir/include/civetweb.h" ] || cp -a "$shared_dir/include/." "$work_dir/include/"
[ -f "$work_dir/build/libcivetweb.so" ] || install -m 0755 "$shared_dir/build/libcivetweb.so" "$work_dir/build/libcivetweb.so"

# Clear stale unlocked run.lock if left behind
if [ -f "$work_dir/run/run.lock" ] && command -v flock >/dev/null 2>&1; then
  if flock -n "$work_dir/run/run.lock" true 2>/dev/null; then
    rm -f "$work_dir/run/run.lock" || true
  fi
fi

echo "activate=ok work_dir=$work_dir"
