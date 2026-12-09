#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$script_dir/_common.sh"

: "${URMA_RUNTIME_BUNDLE_PATH:?set URMA_RUNTIME_BUNDLE_PATH}"
: "${URMA_KMOD_SDK_PATH:?set URMA_KMOD_SDK_PATH}"
: "${UMS_KO_PATH:?set UMS_KO_PATH}"
: "${UMDK_FULL_PAYLOAD_PATH:?set UMDK_FULL_PAYLOAD_PATH}"
: "${OUTPUT_ROOT:?set OUTPUT_ROOT}"
: "${BUILD_WORKSPACE:=/tmp/brainafk-umdk-urma-rootfs-overlay}"
: "${EXPECTED_ABI_ID:=}"
: "${UMDK_RUNTIME_SYSROOT_PATH:=}"

require_dir "$URMA_RUNTIME_BUNDLE_PATH" "URMA runtime bundle"
require_file "$URMA_RUNTIME_BUNDLE_PATH/rootfs.cpio" "base rootfs.cpio"
require_file "$UMS_KO_PATH" "UMS kernel module"
require_file "$UMDK_FULL_PAYLOAD_PATH" "UMDK full source payload"
require_dir "$URMA_KMOD_SDK_PATH" "URMA kmod SDK"
assert_expected_abi "$URMA_KMOD_SDK_PATH" "$EXPECTED_ABI_ID"

base_script_root="$URMA_RUNTIME_BUNDLE_PATH/scripts"
base_runtime_root="$(find_euler_urma_runtime_resource_root || true)"
if [[ -n "$base_runtime_root" && -d "$base_runtime_root/scripts" ]]; then
  base_script_root="$base_runtime_root/scripts"
fi

rootfs="$BUILD_WORKSPACE/rootfs"
payload_extract="$BUILD_WORKSPACE/umdk-full-payload"
rm -rf "$BUILD_WORKSPACE"
mkdir -p "$rootfs" "$payload_extract" "$OUTPUT_ROOT"
rsync -a --delete --exclude '/sdk/' "$URMA_RUNTIME_BUNDLE_PATH/" "$OUTPUT_ROOT/"
mkdir -p "$OUTPUT_ROOT/scripts"
for script_name in init-urma-env.sh check-urma-env.sh run-poc.sh build-poc-initramfs.sh; do
  require_file "$base_script_root/$script_name" "base runtime script $script_name"
  cp "$base_script_root/$script_name" "$OUTPUT_ROOT/scripts/$script_name"
  chmod +x "$OUTPUT_ROOT/scripts/$script_name"
done

(cd "$rootfs" && cpio -id --quiet < "$URMA_RUNTIME_BUNDLE_PATH/rootfs.cpio")
mkdir -p "$rootfs/lib/modules" "$rootfs/scripts" "$rootfs/usr/bin" "$rootfs/usr/lib64/urma"
cp "$UMS_KO_PATH" "$rootfs/lib/modules/ums.ko"
mkdir -p "$OUTPUT_ROOT/modules"
cp "$UMS_KO_PATH" "$OUTPUT_ROOT/modules/ums.ko"

tar -xzf "$UMDK_FULL_PAYLOAD_PATH" -C "$payload_extract"
if [[ ! -d "$payload_extract/rootfs" ]]; then
  echo "UMDK full payload does not contain rootfs/: $UMDK_FULL_PAYLOAD_PATH" >&2
  exit 1
fi
for rel in \
  usr/bin/urma_admin \
  usr/lib64/liburma.so \
  usr/lib64/libummu.so \
  usr/lib64/liburma_common.so \
  usr/lib64/libtpsa.so \
  usr/lib64/urma/liburma-udma.so \
  usr/lib64/urma/liburma_ubagg.so \
  usr/lib64/libdlockm.so \
  usr/lib64/libdlockc.so \
  usr/lib64/libdlocks.so \
  usr/bin/dlock_primary_test \
  usr/bin/dlock_client_test \
  usr/lib64/liburpc_framework.so \
  usr/bin/urpc_admin \
  usr/bin/ums_run \
  usr/sbin/ums_agent; do
  if [[ ! -e "$payload_extract/rootfs/$rel" ]]; then
    echo "UMDK full payload missing required path: $rel" >&2
    exit 1
  fi
done
cp -a "$payload_extract/rootfs/." "$rootfs/"

for payload_bin_dir in "$rootfs/usr/bin" "$rootfs/usr/sbin"; do
  [[ -d "$payload_bin_dir" ]] && find "$payload_bin_dir" -type f -exec chmod 0755 {} +
done
for payload_lib_dir in "$rootfs/usr/lib" "$rootfs/usr/lib64"; do
  [[ -d "$payload_lib_dir" ]] && find "$payload_lib_dir" -type f -name '*.so*' -exec chmod 0755 {} +
done

find_sysroot_library() {
  local lib_name="$1"
  local roots=()
  local root
  local found

  if [[ -n "$UMDK_RUNTIME_SYSROOT_PATH" ]]; then
    roots+=("$UMDK_RUNTIME_SYSROOT_PATH")
  fi
  roots+=(
    "/usr/aarch64-linux-gnu"
    "/usr/lib/gcc-cross/aarch64-linux-gnu"
    "/lib/aarch64-linux-gnu"
    "/usr/lib/aarch64-linux-gnu"
  )
  for root in "${roots[@]}"; do
    [[ -d "$root" ]] || continue
    found="$(find "$root" \( -type f -o -type l \) -name "$lib_name" -print -quit 2>/dev/null || true)"
    if [[ -n "$found" ]]; then
      printf '%s\n' "$found"
      return 0
    fi
  done
  return 1
}

copy_runtime_library() {
  local lib_name="$1"
  local source

  if [[ -n "${copied_runtime_libraries[$lib_name]:-}" ]]; then
    return 0
  fi
  copied_runtime_libraries[$lib_name]=1
  if find "$rootfs" \( -type f -o -type l \) -name "$lib_name" -print -quit | grep -q .; then
    return 0
  fi
  source="$(find_sysroot_library "$lib_name" || true)"
  if [[ -z "$source" ]]; then
    echo "missing AArch64 runtime dependency for UMDK payload: $lib_name" >&2
    exit 1
  fi
  install -D -m 0755 "$source" "$rootfs/usr/lib64/$lib_name"
  while IFS= read -r dependency; do
    [[ -n "$dependency" ]] || continue
    copy_runtime_library "$dependency"
  done < <(readelf -d "$source" 2>/dev/null | sed -n 's#.*Shared library: \[\(.*\)\]#\1#p')
}

copy_elf_interpreter() {
  local elf="$1"
  local interp
  local source

  interp="$(readelf -l "$elf" 2>/dev/null | sed -n 's#.*Requesting program interpreter: \(.*\)]#\1#p' | head -n 1)"
  [[ -n "$interp" ]] || return 0
  [[ -f "$rootfs$interp" ]] && return 0
  source="$(find_sysroot_library "$(basename "$interp")" || true)"
  if [[ -z "$source" ]]; then
    echo "missing AArch64 ELF interpreter for UMDK payload: $interp" >&2
    exit 1
  fi
  install -D -m 0755 "$source" "$rootfs$interp"
}

declare -A copied_runtime_libraries=()
while IFS= read -r -d '' elf; do
  if readelf -h "$elf" >/dev/null 2>&1; then
    if ! readelf -h "$elf" | grep -q 'Machine:.*AArch64'; then
      echo "UMDK payload ELF is not AArch64: $elf" >&2
      exit 1
    fi
    copy_elf_interpreter "$elf"
    while IFS= read -r lib; do
      [[ -n "$lib" ]] || continue
      copy_runtime_library "$lib"
    done < <(readelf -d "$elf" 2>/dev/null | sed -n 's#.*Shared library: \[\(.*\)\]#\1#p')
  fi
done < <(find "$rootfs/usr/bin" "$rootfs/usr/sbin" "$rootfs/usr/lib" "$rootfs/usr/lib64" \
  -type f -print0 2>/dev/null)

order_file="$rootfs/scripts/module-load-order.txt"
if [[ ! -f "$order_file" && -f "$OUTPUT_ROOT/artifacts/module-load-order.txt" ]]; then
  cp "$OUTPUT_ROOT/artifacts/module-load-order.txt" "$order_file"
fi
touch "$order_file"
grep -qx 'ums.ko' "$order_file" || printf '%s\n' 'ums.ko' >> "$order_file"
mkdir -p "$OUTPUT_ROOT/artifacts"
cp "$order_file" "$OUTPUT_ROOT/artifacts/module-load-order.txt"
find "$OUTPUT_ROOT/modules" -maxdepth 1 -type f -name '*.ko' -printf '%f\n' | sort \
  > "$OUTPUT_ROOT/artifacts/module-list.txt"
printf '%s\n' "$UMDK_FULL_PAYLOAD_PATH" > "$OUTPUT_ROOT/artifacts/umdk-full-payload-source.txt"
if [[ -d "$payload_extract/artifacts" ]]; then
  cp -a "$payload_extract/artifacts/." "$OUTPUT_ROOT/artifacts/"
fi
cam_status="$(
  sed -n 's/^CAM_STATUS=//p' "$payload_extract/artifacts/umdk-full-payload-manifest.env" \
    2>/dev/null | head -n 1
)"
cam_status="${cam_status:-unknown}"
find "$rootfs/usr/bin" "$rootfs/usr/sbin" "$rootfs/usr/lib" "$rootfs/usr/lib64" \
  -type f \( -perm -0100 -o -name '*.so*' \) -printf '%P\n' 2>/dev/null | sort \
  > "$OUTPUT_ROOT/artifacts/umdk-user-payload-list.txt"
cat > "$OUTPUT_ROOT/artifacts/overlay-manifest.env" <<EOF
BASE_RUNTIME=$URMA_RUNTIME_BUNDLE_PATH
KMOD_SDK=$URMA_KMOD_SDK_PATH
SDK_ABI_ID=$(read_sdk_abi_id "$URMA_KMOD_SDK_PATH")
UMDK_FULL_PAYLOAD=$UMDK_FULL_PAYLOAD_PATH
UMDK_SOURCE_PAYLOAD=cam,ulock,urma,urpc,usock
CAM_STATUS=$cam_status
CAM_ASC_SUPPORTED=$([[ "$cam_status" == "built" ]] && echo true || echo false)
UMS_KO=$UMS_KO_PATH
EOF

(cd "$rootfs" && find . -print0 | cpio --null -ov --format=newc > "$OUTPUT_ROOT/rootfs.cpio" 2>/dev/null)

cat > "$OUTPUT_ROOT/README.md" <<EOF
# BrainAFK UMDK URMA Overlay QEMU Runtime

该 runtime 将当前 UMDK src payload 与 ums.ko overlay 到预构建 URMA QEMU base。

- Base runtime: $URMA_RUNTIME_BUNDLE_PATH
- SDK ABI ID: $(read_sdk_abi_id "$URMA_KMOD_SDK_PATH")
- UMDK full payload: $UMDK_FULL_PAYLOAD_PATH
- UMS module: modules/ums.ko

## 可用二进制与模块

guest 内已包含从当前 UMDK 源码构建出的主要用户态工具：

- URMA: /usr/bin/urma_admin, /usr/bin/urma_ping, /usr/bin/urma_perftest,
  /usr/bin/urma_sample
- DLock: /usr/bin/dlock_primary_test, /usr/bin/dlock_client_test,
  /usr/bin/dlock_client_object_test
- URPC/UMQ: /usr/bin/urpc_admin, /usr/bin/urpc_framework_example,
  /usr/bin/urpc_framework_perftest, /usr/bin/umq_example, /usr/bin/umq_perftest
- UMS: /usr/sbin/ums_agent, /usr/bin/ums_run, /usr/lib/libums-preload.so,
  /lib/modules/ums.ko
- URMA providers/libs: /usr/lib64/urma/liburma-udma.so,
  /usr/lib64/urma/liburma_ubagg.so, /usr/lib64/liburma.so,
  /usr/lib64/libtpsa.so, /usr/lib64/libummu.so

完整用户态 payload 清单见 artifacts/umdk-user-payload-list.txt；内核模块清单见
artifacts/module-list.txt。当前环境默认不支持 CAM/ASC/Ascend operator。

PoC 默认使用 scripts/run-poc.sh '<guest command>' 注入一次性 initramfs 并启动
QEMU。需要手工调试时运行 ./start-qemu.sh，进入 guest 后执行
/scripts/check-urma-env.sh。
EOF
