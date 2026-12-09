#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and (.[0].slot_id // "") != ""' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
sdk_dir="$(jq -r '.sdk_dir // empty' "$slot_json")"
[ -n "$work_dir" ] && [ -n "$sdk_dir" ] || { echo "missing work_dir or sdk_dir in slot json" >&2; exit 2; }

local_src="${1:-}"
mod_name="${2:-urma_sim}"
[ -f "$local_src" ] || { echo "missing module source: $local_src" >&2; exit 2; }
[[ "$mod_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "invalid module name: $mod_name" >&2; exit 2; }

mod_src_dir="$work_dir/mod_src"
mod_in_dir="$work_dir/mod_in"
rm -rf "$mod_src_dir"
mkdir -p "$mod_src_dir" "$mod_in_dir"

cp "$local_src" "$mod_src_dir/${mod_name}.c"
cat > "$mod_src_dir/Makefile" <<EOF
obj-m += ${mod_name}.o
KDIR ?= ${sdk_dir}/kernel-build
URMA_SRC ?= ${sdk_dir}/kernel-source
ccflags-y += -I\$(URMA_SRC)/include -I\$(URMA_SRC)/drivers/ub/urma/ubcore
all:
	\$(MAKE) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -C \$(KDIR) M=\$(CURDIR) modules
EOF

make -C "$mod_src_dir" all
cp "$mod_src_dir/${mod_name}.ko" "$mod_in_dir/${mod_name}.ko"
file "$mod_in_dir/${mod_name}.ko"
echo "built_module=$mod_in_dir/${mod_name}.ko"
