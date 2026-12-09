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
[ -f "$local_src" ] || { echo "missing local source: $local_src" >&2; exit 2; }
[[ "$bin_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "invalid binary name: $bin_name" >&2; exit 2; }

mkdir -p "$work_dir/poc_in"
out_bin="$work_dir/poc_in/$bin_name"

if printf '#include <stdio.h>\n' | aarch64-linux-gnu-gcc -E - >/dev/null 2>&1; then
  aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -o "$out_bin" "$local_src"
else
  cross_image="${POCENV_CROSS_IMAGE:-}"
  if [ -z "$cross_image" ]; then
    for candidate in openeuler-urma-builder:latest linux-kernel-misc-driver-ssh-host:latest; do
      if docker image inspect "$candidate" >/dev/null 2>&1; then
        cross_image="$candidate"
        break
      fi
    done
  fi
  [ -n "$cross_image" ] || {
    echo "host aarch64-linux-gnu-gcc lacks ARM64 libc headers and no cross-compiler Docker image was found" >&2
    exit 2
  }
  src_abs="$(cd "$(dirname "$local_src")" && pwd)/$(basename "$local_src")"
  docker run --rm --user "$(id -u):$(id -g)" \
    -v "$(dirname "$src_abs"):/src:ro" \
    -v "$work_dir/poc_in:/out" \
    --entrypoint aarch64-linux-gnu-gcc \
    "$cross_image" \
    -static -O2 -Wall -Wextra -o "/out/$bin_name" "/src/$(basename "$src_abs")"
fi

file "$out_bin"
echo "built=$out_bin"
