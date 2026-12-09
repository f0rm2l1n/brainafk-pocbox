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

local_src="${1:-}"
bin_name="${2:-poc}"
[ -f "$local_src" ] || { echo "missing local PoC source: $local_src" >&2; exit 2; }
[[ "$bin_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "invalid binary name: $bin_name" >&2; exit 2; }

lib_path="$work_dir/build/libcivetweb.so"
test -s "$lib_path" || { echo "missing slot library: $lib_path" >&2; exit 2; }

out_bin="$work_dir/build/$bin_name"
gcc -Wall -Wextra -O1 -g -fno-omit-frame-pointer -fsanitize=address \
  -DNO_SSL -DUSE_WEBSOCKET -DUSE_ZLIB -DMG_EXPERIMENTAL_INTERFACES \
  -I"$work_dir/include" \
  "$local_src" \
  "$lib_path" \
  -Wl,-rpath,"$work_dir/build" \
  -lz -lpthread -ldl \
  -o "$out_bin"

echo "built=$out_bin"
