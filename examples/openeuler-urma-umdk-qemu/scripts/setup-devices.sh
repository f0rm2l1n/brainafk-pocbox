#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
shared_dir="$repo_root/artifacts/shared"
slots_dir="$repo_root/artifacts/slots"
inventory="$repo_root/slots/slots.jsonl"

for cmd in qemu-system-aarch64 aarch64-linux-gnu-gcc make jq cpio; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "missing required tool: $cmd" >&2; exit 2; }
done

default_min_base="/home/linmalin/aiaiai/brainafk-data/environment-assets/euler_urma_kasan_qemu/olk-6.6-a839ff-urma-kasan-arm64-min-test/base-runtime"
default_min_overlay="/home/linmalin/aiaiai/brainafk-data/environment-assets/umdk_urma_overlay_qemu/olk-6.6-a839ff-arm64-kasan-overlay-min-test/overlay-runtime"
default_archive="/home/linmalin/aiaiai/brainafk-data/environment-assets/umdk_urma_overlay_qemu/umdk-urma-overlay-min-test-assets.tar.zst"

base_dir="${URMA_BASE_RUNTIME_DIR:-}"
overlay_dir="${URMA_OVERLAY_RUNTIME_DIR:-}"
archive_path="${UMDK_URMA_ASSET_ARCHIVE_PATH:-}"

mkdir -p "$shared_dir" "$slots_dir" "$repo_root/slots" "$repo_root/artifacts/evidence"

if [ -z "$base_dir" ] && [ -d "$default_min_base" ]; then
  base_dir="$default_min_base"
  if [ -z "$overlay_dir" ] && [ -d "$default_min_overlay" ]; then
    overlay_dir="$default_min_overlay"
  fi
fi

if [ -z "$base_dir" ]; then
  if [ -z "$archive_path" ] && [ -f "$default_archive" ]; then
    archive_path="$default_archive"
  fi
  if [ -n "$archive_path" ] && [ -f "$archive_path" ]; then
    echo "extracting asset archive: $archive_path" >&2
    extract_dir="$repo_root/artifacts/extracted-assets"
    rm -rf "$extract_dir"
    mkdir -p "$extract_dir"
    tar --zstd -xf "$archive_path" -C "$extract_dir"
    base_dir="$(find "$extract_dir" -maxdepth 3 -type d -name base-runtime | head -n1)"
    overlay_dir="$(find "$extract_dir" -maxdepth 3 -type d -name overlay-runtime | head -n1 || true)"
  fi
fi

if [ -z "$base_dir" ] || [ ! -d "$base_dir" ]; then
  cat >&2 <<'MSG'
missing openEuler URMA/UMDK base runtime. Provide one of:
  1. URMA_BASE_RUNTIME_DIR=/path/to/base-runtime (and optional URMA_OVERLAY_RUNTIME_DIR=/path/to/overlay-runtime)
  2. UMDK_URMA_ASSET_ARCHIVE_PATH=/path/to/umdk-urma-overlay-min-test-assets.tar.zst
  3. Run ./scripts/build-from-source.sh to clone & build the latest openEuler OLK-6.6 + UMDK hybrid runtime.
MSG
  exit 2
fi

active_rt="${overlay_dir:-$base_dir}"
kernel_src="$active_rt/build/arch/arm64/boot/Image"
rootfs_src="$active_rt/rootfs.cpio"
modules_src="$active_rt/modules"
sdk_src="$base_dir/sdk/olk_urma_kmod_sdk"

for req in "$kernel_src" "$rootfs_src" "$modules_src" "$sdk_src/kernel-build" "$sdk_src/kernel-source"; do
  test -e "$req" || { echo "missing required asset: $req" >&2; exit 2; }
done

rm -rf "$shared_dir/runtime" "$shared_dir/modules" "$shared_dir/sdk" "$shared_dir/scripts" "$shared_dir/simulator"
mkdir -p "$shared_dir/runtime" "$shared_dir/modules" "$shared_dir/sdk" "$shared_dir/scripts" "$shared_dir/simulator"

cp "$kernel_src" "$shared_dir/runtime/Image"
cp "$rootfs_src" "$shared_dir/runtime/rootfs.cpio"
chmod 0444 "$shared_dir/runtime/Image" "$shared_dir/runtime/rootfs.cpio"

cp -a "$modules_src/." "$shared_dir/modules/"
chmod 0444 "$shared_dir/modules/"*.ko 2>/dev/null || true

cp "$repo_root/runtime/scripts/build-poc-initramfs.sh" "$shared_dir/scripts/build-poc-initramfs.sh"
cp "$repo_root/runtime/scripts/check-urma-env.sh" "$shared_dir/scripts/check-urma-env.sh"
chmod 0755 "$shared_dir/scripts/"*.sh

cp -a "$repo_root/runtime/simulator/." "$shared_dir/simulator/"
cp -a "$sdk_src" "$shared_dir/sdk/olk_urma_kmod_sdk"

# Fix out-of-tree kernel-build Makefile/source symlink so host KDIR builds work directly
sdk_dst="$shared_dir/sdk/olk_urma_kmod_sdk"
printf '# Automatically generated for local kmod builds\ninclude %s/kernel-source/Makefile\n' "$sdk_dst" \
  > "$sdk_dst/kernel-build/Makefile"
ln -sfn "$sdk_dst/kernel-source" "$sdk_dst/kernel-build/source"

inventory_tmp="$(mktemp "$repo_root/slots/.slots.jsonl.XXXXXX")"
trap 'rm -f "$inventory_tmp"' EXIT

for number in 1 2; do
  slot_id="openeuler-slot-$number"
  work_dir="$slots_dir/$slot_id"
  rm -rf -- "$work_dir"
  mkdir -p "$work_dir/runtime" "$work_dir/modules" "$work_dir/poc_in" \
    "$work_dir/mod_in" "$work_dir/mod_src" "$work_dir/run" "$work_dir/evidence"
  cp -l "$shared_dir/runtime/Image" "$work_dir/runtime/Image" 2>/dev/null || cp "$shared_dir/runtime/Image" "$work_dir/runtime/Image"
  cp "$shared_dir/runtime/rootfs.cpio" "$work_dir/runtime/rootfs.cpio"
  chmod 0444 "$work_dir/runtime/Image" "$work_dir/runtime/rootfs.cpio"
  cp -a "$shared_dir/modules/." "$work_dir/modules/"

  python3 - "$slot_id" "$work_dir" "$shared_dir" "$sdk_dst" >> "$inventory_tmp" <<'PY'
import json, sys
slot_id, work_dir, shared_dir, sdk_dir = sys.argv[1:]
print(json.dumps({
    "slot_id": slot_id,
    "transport": {"kind": "local"},
    "work_dir": work_dir,
    "shared_dir": shared_dir,
    "sdk_dir": sdk_dir,
}, ensure_ascii=False, separators=(",", ":")))
PY
done

mv -f "$inventory_tmp" "$inventory"
trap - EXIT

echo "setup=ok"
echo "slot_count=2"
echo "runtime_source=$active_rt"
echo "slots=$inventory"
