#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and (.[0].slot_id // "") != ""' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
[ -n "$work_dir" ] || { echo "missing work_dir in slot json" >&2; exit 2; }

if [ "$#" -ge 1 ]; then
  custom_src="$1"
  [ -f "$custom_src" ] || { echo "missing source file: $custom_src" >&2; exit 2; }
  cp "$custom_src" "$work_dir/src/civetweb.c"
fi

make -C "$work_dir" clean >/dev/null 2>&1 || true
make -C "$work_dir" TARGET="$work_dir/build/libcivetweb.so"
echo "built_lib=$work_dir/build/libcivetweb.so"
