#!/usr/bin/env bash
set -euo pipefail

: "${PROJECT_REPO_PATH:?}"
: "${UMDK_REPO_PATH:=}"
: "${BUILD_WORKSPACE:?}"
: "${OUTPUT_ROOT:?}"
: "${TEMPLATE_ROOT:?}"
: "${KERNEL_COMMIT:=}"
: "${ABI_ID:=}"
: "${JOBS:=nproc}"
: "${UMDK_URMA_PACKAGE_PATH:=}"
: "${UMDK_RUNTIME_SYSROOT_PATH:=}"
: "${BUILD_ALL_KERNEL_MODULES:=0}"
: "${REUSE_KERNEL_BUILD:=0}"
: "${KEEP_KERNEL_BUILD:=$REUSE_KERNEL_BUILD}"
: "${INCLUDE_UMDK_OVERLAY:=1}"

if [[ "$JOBS" == "nproc" ]]; then
  JOBS="$(nproc)"
fi

assert_aarch64_busybox() {
  local busybox_path="$1"

  if [[ ! -f "$busybox_path" ]]; then
    echo "missing preset busybox asset: $busybox_path" >&2
    return 1
  fi
  if ! readelf -h "$busybox_path" 2>/dev/null | grep -q 'Machine:.*AArch64'; then
    echo "preset busybox asset is not an AArch64 ELF: $busybox_path" >&2
    return 1
  fi
}

check_config_state() {
  local config_path="$1"
  local symbol="$2"
  local expected="$3"
  local actual=""

  if [[ "$expected" == "n" ]]; then
    if grep -q "^# ${symbol} is not set$" "$config_path"; then
      return 0
    fi
    actual="$(grep -E "^${symbol}=" "$config_path" | head -n 1 | cut -d= -f2-)"
    actual="${actual:-unset}"
    echo "expected ${symbol}=n but found ${actual}" >&2
    return 1
  fi

  actual="$(grep -E "^${symbol}=" "$config_path" | head -n 1 | cut -d= -f2-)"
  if [[ "$actual" != "$expected" ]]; then
    actual="${actual:-unset}"
    echo "expected ${symbol}=${expected} but found ${actual}" >&2
    return 1
  fi
}

is_aarch64_elf() {
  local path="$1"

  readelf -h "$path" 2>/dev/null | grep -q 'Machine:.*AArch64'
}

assert_aarch64_elf() {
  local path="$1"

  if ! is_aarch64_elf "$path"; then
    echo "expected an AArch64 ELF: $path" >&2
    return 1
  fi
}

sha256_file() {
  local path="$1"

  if [[ -f "$path" ]]; then
    sha256sum "$path" | awk '{print $1}'
  else
    printf '%s\n' "missing"
  fi
}

discover_umdk_package() {
  if [[ -n "$UMDK_URMA_PACKAGE_PATH" ]]; then
    if [[ ! -f "$UMDK_URMA_PACKAGE_PATH" ]]; then
      echo "UMDK_URMA_PACKAGE_PATH does not exist: $UMDK_URMA_PACKAGE_PATH" >&2
      return 1
    fi
    printf '%s\n' "$UMDK_URMA_PACKAGE_PATH"
    return 0
  fi

  find "$UMDK_REPO_PATH/src/urma" -maxdepth 1 -type f -name 'urma-bazel-*.tar.gz' \
    -printf '%T@ %p\n' | sort -nr | awk 'NR == 1 {print $2}'
}

find_rootfs_library() {
  local lib_name="$1"

  find "$rootfs" \( -type f -o -type l \) -name "$lib_name" -print -quit
}

find_sysroot_library() {
  local lib_name="$1"
  local search_roots=()
  local root
  local found

  if [[ -n "$UMDK_RUNTIME_SYSROOT_PATH" ]]; then
    search_roots+=("$UMDK_RUNTIME_SYSROOT_PATH")
  fi
  search_roots+=(
    "/usr/aarch64-linux-gnu"
    "/usr/lib/gcc-cross/aarch64-linux-gnu"
    "/lib/aarch64-linux-gnu"
    "/usr/lib/aarch64-linux-gnu"
  )

  for root in "${search_roots[@]}"; do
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
  local existing
  local source

  existing="$(find_rootfs_library "$lib_name" || true)"
  if [[ -n "$existing" ]]; then
    return 0
  fi

  source="$(find_sysroot_library "$lib_name" || true)"
  if [[ -z "$source" ]]; then
    echo "missing AArch64 runtime dependency for UMDK payload: $lib_name" >&2
    echo "provide UMDK_RUNTIME_SYSROOT_PATH with this library, or use a fuller UMDK package" >&2
    return 1
  fi
  assert_aarch64_elf "$source"
  install -D -m 0755 "$source" "$rootfs/usr/lib64/$lib_name"
}

copy_elf_interpreter() {
  local elf="$1"
  local interp
  local source

  interp="$(readelf -l "$elf" 2>/dev/null | sed -n 's#.*Requesting program interpreter: \(.*\)]#\1#p' | head -n 1)"
  [[ -n "$interp" ]] || return 0
  if [[ -f "$rootfs$interp" ]]; then
    return 0
  fi

  source="$(find_sysroot_library "$(basename "$interp")" || true)"
  if [[ -z "$source" ]]; then
    echo "missing AArch64 ELF interpreter for UMDK payload: $interp" >&2
    echo "provide UMDK_RUNTIME_SYSROOT_PATH with this interpreter" >&2
    return 1
  fi
  assert_aarch64_elf "$source"
  install -D -m 0755 "$source" "$rootfs$interp"
}

copy_elf_needed_libraries() {
  local elf="$1"
  local lib

  copy_elf_interpreter "$elf"
  while IFS= read -r lib; do
    [[ -n "$lib" ]] || continue
    copy_runtime_library "$lib"
  done < <(readelf -d "$elf" 2>/dev/null | sed -n 's#.*Shared library: \[\(.*\)\]#\1#p')
}

stage_umdk_urma_payload() {
  local package
  local extract_dir="$work/umdk-urma-package"
  local payload_rootfs
  local required_paths=(
    "usr/bin/urma_admin"
    "usr/lib64/liburma.so"
    "usr/lib64/liburma_common.so"
    "usr/lib64/libtpsa.so"
    "usr/lib64/urma/liburma-udma.so"
    "usr/lib64/urma/liburma_ubagg.so"
  )
  local rel
  local elf

  package="$(discover_umdk_package || true)"
  if [[ -z "$package" ]]; then
    echo "missing UMDK URMA package; set UMDK_URMA_PACKAGE_PATH or build urma-bazel-*.tar.gz under UMDK_REPO_PATH/src/urma" >&2
    exit 1
  fi

  rm -rf "$extract_dir"
  mkdir -p "$extract_dir"
  tar -xzf "$package" -C "$extract_dir"
  payload_rootfs="$extract_dir/rootfs"
  if [[ ! -d "$payload_rootfs" ]]; then
    echo "UMDK package does not contain rootfs/: $package" >&2
    exit 1
  fi

  for rel in "${required_paths[@]}"; do
    if [[ ! -e "$payload_rootfs/$rel" ]]; then
      echo "UMDK package missing required payload path: $rel" >&2
      exit 1
    fi
  done

  find "$payload_rootfs/usr/bin" "$payload_rootfs/usr/lib64" -type f -print0 |
    while IFS= read -r -d '' elf; do
      if readelf -h "$elf" >/dev/null 2>&1; then
        assert_aarch64_elf "$elf"
      fi
    done

  cp -a "$payload_rootfs/." "$rootfs/"
  mkdir -p "$rootfs/usr/lib64" "$rootfs/usr/lib64/urma" "$rootfs/etc" "$rootfs/usr/bin"

  find "$rootfs/usr/bin" "$rootfs/usr/lib64" -type f -print0 |
    while IFS= read -r -d '' elf; do
      if is_aarch64_elf "$elf"; then
        copy_elf_needed_libraries "$elf"
      fi
    done

  printf '%s\n' "$package" > "$out/artifacts/umdk-urma-package-source.txt"
  find "$rootfs/usr/bin" "$rootfs/usr/lib64" -type f \
    \( -perm -0100 -o -name '*.so*' \) -printf '%P\n' | sort \
    > "$out/artifacts/umdk-user-payload-list.txt"
}

export_kmod_sdk() {
  local sdk="$out/sdk/olk_urma_kmod_sdk"
  local effective_abi_id="$ABI_ID"
  local effective_kernel_commit="$KERNEL_COMMIT"
  local kernel_commit_short
  local kernel_release

  if [[ -z "$effective_kernel_commit" ]]; then
    effective_kernel_commit="$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)"
  fi
  effective_kernel_commit="${effective_kernel_commit:-unknown}"
  kernel_commit_short="${effective_kernel_commit:0:6}"

  if [[ -z "$effective_abi_id" ]]; then
    effective_abi_id="olk-6.6-${kernel_commit_short:-unknown}-urma-kasan-arm64"
  fi

  rm -rf "$sdk"
  mkdir -p "$sdk/kernel-source" "$sdk/kernel-build" "$sdk/artifacts"
  rsync -a --delete --exclude='.git' "$repo/" "$sdk/kernel-source/"
  rsync -a --delete "$kernel_build/" "$sdk/kernel-build/"

  kernel_release="$(make -s -C "$repo" O="$kernel_build" ARCH=arm64 \
    CROSS_COMPILE=aarch64-linux-gnu- kernelrelease 2>/dev/null || true)"

  cat > "$sdk/abi-manifest.env" <<EOF
ABI_ID=$effective_abi_id
ARCH=arm64
CROSS_COMPILE=aarch64-linux-gnu-
KERNEL_COMMIT=$effective_kernel_commit
EFFECTIVE_KERNEL_COMMIT=$effective_kernel_commit
KERNEL_RELEASE=${kernel_release:-unknown}
KERNEL_CONFIG_SHA256=$(sha256_file "$kernel_build/.config")
MODULE_SYMVERS_SHA256=$(sha256_file "$kernel_build/Module.symvers")
INCLUDE_UMDK_OVERLAY=$INCLUDE_UMDK_OVERLAY
EOF

  cat > "$sdk/README.md" <<EOF
# OLK URMA Kernel Module SDK

This SDK is exported by the euler_urma_kasan_qemu base platform build.

- ABI ID: $effective_abi_id
- Architecture: arm64
- Kernel release: ${kernel_release:-unknown}
- Source root: kernel-source
- Prepared build root: kernel-build

Build an external module with:

\`\`\`bash
make -C "\$SDK/kernel-source" O="\$SDK/kernel-build" \\
  M=/path/to/external/module ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- modules
\`\`\`

The SDK is ABI-bound to the exported runtime bundle. Do not use it with another
kernel Image, rootfs, or Module.symvers.
EOF

  cp "$kernel_build/.config" "$sdk/artifacts/kernel.config"
  cp "$kernel_build/Module.symvers" "$sdk/artifacts/Module.symvers"
  printf '%s\n' "$effective_abi_id" > "$out/artifacts/abi-id.txt"
  cp "$sdk/abi-manifest.env" "$out/artifacts/kmod-sdk-abi-manifest.env"
}

repo="/src"
out="/out"
work="/work"
kernel_build="$work/kernel-build"
sim_build="$work/urma-sim"
ums_build="$work/ums-kmod"
rootfs="$work/rootfs"
busybox_source="$TEMPLATE_ROOT/rootfs/bin/busybox"
ums_source="$UMDK_REPO_PATH/src/usock/ums/kmod/ums"

if [[ "$REUSE_KERNEL_BUILD" != "1" ]]; then
  rm -rf "$kernel_build"
fi
rm -rf "$sim_build" "$ums_build" "$rootfs" "$work/umdk-urma-package"
rm -rf "$out/modules" "$out/artifacts"
mkdir -p "$kernel_build" "$sim_build" "$ums_build" "$rootfs" "$out/build/arch/arm64/boot" \
  "$out/build" "$out/modules" "$out/logs" "$out/artifacts"

cp -a "$TEMPLATE_ROOT/simulator/." "$sim_build/"
assert_aarch64_busybox "$busybox_source"
if [[ "$INCLUDE_UMDK_OVERLAY" == "1" ]]; then
  if [[ -z "$UMDK_REPO_PATH" || ! -f "$ums_source/Kbuild" ]]; then
    echo "missing UMDK UMS kernel module source: $ums_source/Kbuild" >&2
    exit 1
  fi
fi

if [[ "$REUSE_KERNEL_BUILD" == "1" && -f "$kernel_build/.config" ]]; then
  echo "reusing existing kernel build tree: $kernel_build"
else
  make -C "$repo" O="$kernel_build" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- openeuler_defconfig
  "$repo/scripts/config" --file "$kernel_build/.config" \
    -e MODULES \
    -e MODULE_UNLOAD \
    -e MODULE_FORCE_LOAD \
    -e BLK_DEV_INITRD \
    -e DEVTMPFS \
    -e DEVTMPFS_MOUNT \
    -e DEBUG_KERNEL \
    -e DEBUG_INFO \
    -d DEBUG_INFO_BTF \
    -e DEBUG_FS \
    -e KALLSYMS \
    -e KALLSYMS_ALL \
    -e KASAN \
    -e KASAN_GENERIC \
    -e KASAN_OUTLINE \
    -e KASAN_STACK \
    -e KASAN_VMALLOC \
    -e UB \
    -e UB_UBUS \
    -m UB_UBUS_BUS \
    -e UB_UBUS_USI \
    -m UB_HISI_UBUS \
    -m UB_UBFI \
    -e UB_UMMU_CORE \
    -e UB_UMMU_BASE \
    -e UB_UBMEM_UMMU \
    -e ACPI_BUTTON \
    -e ACPI_POWER_NOTIFIER_CHAIN \
    -e UDFI \
    -m UDFI_CIS \
    -m UDFI_ODF \
    -m UB_UBASE \
    -m UB_URMA \
    -m UB_UMMU \
    -m UB_UMMU_CORE_DRIVER \
    -m UB_CDMA \
    -m UB_UBDEVSHM \
    -m UB_UBMEMPFD \
    -m OBMM \
    -m UB_UDMA \
    -m UB_SENTRY \
    -m UB_SENTRY_REMOTE
  make -C "$repo" O="$kernel_build" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
fi

expected_config=(
  "CONFIG_MODULES=y"
  "CONFIG_DEBUG_FS=y"
  "CONFIG_KASAN=y"
  "CONFIG_UB=y"
  "CONFIG_UB_UBUS=y"
  "CONFIG_UB_UBUS_BUS=m"
  "CONFIG_UB_UBUS_USI=y"
  "CONFIG_UB_HISI_UBUS=m"
  "CONFIG_UB_UBFI=m"
  "CONFIG_UB_UMMU_CORE=y"
  "CONFIG_UB_UMMU_BASE=y"
  "CONFIG_UB_UBMEM_UMMU=y"
  "CONFIG_UDFI=y"
  "CONFIG_UDFI_CIS=m"
  "CONFIG_UDFI_ODF=m"
  "CONFIG_UB_UBASE=m"
  "CONFIG_UB_URMA=m"
  "CONFIG_UB_UMMU=m"
  "CONFIG_UB_UMMU_CORE_DRIVER=m"
  "CONFIG_UB_CDMA=m"
  "CONFIG_UB_UBDEVSHM=m"
  "CONFIG_UB_UBMEMPFD=m"
  "CONFIG_OBMM=m"
  "CONFIG_UB_UDMA=m"
  "CONFIG_UB_SENTRY=m"
  "CONFIG_UB_SENTRY_REMOTE=m"
)
for item in "${expected_config[@]}"; do
  symbol="${item%%=*}"
  expected="${item#*=}"
  check_config_state "$kernel_build/.config" "$symbol" "$expected"
done

if [[ "$BUILD_ALL_KERNEL_MODULES" == "1" ]]; then
  make -C "$repo" O="$kernel_build" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$JOBS" Image modules
else
  make -C "$repo" O="$kernel_build" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$JOBS" Image modules_prepare
  if [[ -f "$kernel_build/vmlinux.symvers" ]]; then
    cp "$kernel_build/vmlinux.symvers" "$kernel_build/Module.symvers"
  fi
  selected_module_dirs=(
    "drivers/iommu/hisilicon/ummu-core"
    "drivers/ub/ubfi"
    "drivers/ub/ubus"
    "drivers/ub/ubus/vendor/hisilicon"
    "drivers/ub/ubase"
    "drivers/ub/obmm"
    "drivers/ub/cdma"
    "drivers/ub/urma/ubcore"
    "drivers/ub/urma/uburma"
    "drivers/ub/urma/ubagg"
    "drivers/ub/urma/ulp/ipourma"
    "drivers/ub/urma/hw/udma"
    "drivers/firmware/uvb"
    "drivers/ub/sentry"
    "drivers/ub/ubdevshm"
    "drivers/ub/ubmempfd"
  )
  for module_dir in "${selected_module_dirs[@]}"; do
    make -C "$repo" O="$kernel_build" M="$module_dir" ARCH=arm64 \
      CROSS_COMPILE=aarch64-linux-gnu- \
      KCFLAGS="-I$repo/drivers/ub/urma/ubcore" \
      -j"$JOBS" modules
    if [[ -f "$kernel_build/$module_dir/Module.symvers" ]]; then
      cat "$kernel_build/$module_dir/Module.symvers" >> "$kernel_build/Module.symvers"
    fi
  done
fi

make -C "$repo" O="$kernel_build" M="$sim_build" ARCH=arm64 \
  CROSS_COMPILE=aarch64-linux-gnu- URMA_SRC="$repo" modules

if [[ "$INCLUDE_UMDK_OVERLAY" == "1" ]]; then
  rsync -a --delete "$ums_source/" "$ums_build/"
  sed -i 's#-I/home/wh/Projects/umdk/src/usock/ums/kmod/ums#-I$(src)#g' "$ums_build/Kbuild"
  if grep -q '/home/wh/Projects/umdk' "$ums_build/Kbuild"; then
    echo "UMS Kbuild still contains a developer-local include path" >&2
    exit 1
  fi
  make -C "$repo" O="$kernel_build" M="$ums_build" ARCH=arm64 \
    CROSS_COMPILE=aarch64-linux-gnu- modules
fi

cp "$kernel_build/arch/arm64/boot/Image" "$out/build/arch/arm64/boot/Image"
cp "$kernel_build/vmlinux" "$out/build/vmlinux"
cp "$kernel_build/.config" "$out/artifacts/kernel.config"
export_kmod_sdk
runtime_modules=(
  "ummu-core.ko"
  "ubfi.ko"
  "ubus.ko"
  "hisi_ubus.ko"
  "ubase.ko"
  "obmm.ko"
  "cdma.ko"
  "ubdevshm.ko"
  "ubmempfd.ko"
  "ubcore.ko"
  "uburma.ko"
  "ubagg.ko"
  "udma.ko"
  "ipourma.ko"
  "odf.ko"
  "cis.ko"
  "sentry_msg_helper.ko"
  "sentry_reporter.ko"
  "sentry_urma_comm.ko"
  "sentry_uvb_comm.ko"
  "sentry_remote_reporter.ko"
)
for module in "${runtime_modules[@]}"; do
  module_path="$(find "$kernel_build" -type f -name "$module" -print -quit)"
  if [[ -z "$module_path" ]]; then
    echo "missing required URMA runtime module: $module" >&2
    exit 1
  fi
  cp "$module_path" "$out/modules/"
done
cp "$sim_build/urma_sim.ko" "$out/modules/urma_sim.ko"
required_modules=(
  "${runtime_modules[@]}"
  "urma_sim.ko"
)
if [[ "$INCLUDE_UMDK_OVERLAY" == "1" ]]; then
  cp "$ums_build/ums.ko" "$out/modules/ums.ko"
  required_modules+=("ums.ko")
fi
for module in "${required_modules[@]}"; do
  if [[ ! -f "$out/modules/$module" ]]; then
    echo "missing required URMA runtime module: $module" >&2
    exit 1
  fi
done
printf '%s\n' "${required_modules[@]}" > "$out/artifacts/module-load-order.txt"

mkdir -p "$rootfs/bin" "$rootfs/sbin" "$rootfs/proc" "$rootfs/sys" "$rootfs/dev" \
  "$rootfs/tmp" "$rootfs/run" "$rootfs/lib/modules" "$rootfs/scripts"
ln -s /lib/modules "$rootfs/modules"
cp "$busybox_source" "$rootfs/bin/busybox"
chmod 0755 "$rootfs/bin/busybox"
for applet in sh ash cat chmod chown cpio dmesg echo grep insmod ls lsmod mkdir mknod \
  mount poweroff ps reboot rm rmmod sed setsid sleep stty sync touch umount \
  uname cttyhack mdev halt; do
  ln -sf /bin/busybox "$rootfs/bin/$applet"
  ln -sf /bin/busybox "$rootfs/sbin/$applet"
done
cp "$TEMPLATE_ROOT/rootfs/init" "$rootfs/init"
chmod +x "$rootfs/init"
cp "$TEMPLATE_ROOT/scripts/init-urma-env.sh" "$rootfs/scripts/init-urma-env.sh"
chmod +x "$rootfs/scripts/init-urma-env.sh"
cp "$TEMPLATE_ROOT/scripts/check-urma-env.sh" "$rootfs/scripts/check-urma-env.sh"
chmod +x "$rootfs/scripts/check-urma-env.sh"
cp "$out/artifacts/module-load-order.txt" "$rootfs/scripts/module-load-order.txt"
cp "$out/modules/"*.ko "$rootfs/lib/modules/"
if [[ "$INCLUDE_UMDK_OVERLAY" == "1" ]]; then
  stage_umdk_urma_payload
fi
(cd "$rootfs" && find . -print0 | cpio --null -ov --format=newc > "$out/rootfs.cpio")

cat > "$out/start-qemu.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
host_arch="$(uname -m)"
initrd_path="${BRAINAFK_INITRD_PATH:-$runtime_root/rootfs.cpio}"
kernel_append="${BRAINAFK_KERNEL_APPEND:-console=ttyAMA0 quiet nokaslr panic=1 selinux=0}"
qemu_args=(
  -machine virt
  -cpu max
  -m 4G
  -kernel "$runtime_root/build/arch/arm64/boot/Image"
  -initrd "$initrd_path"
  -append "$kernel_append"
  -nographic
  -serial stdio
  -monitor none
  -no-reboot
)

if [[ -e /dev/kvm && ( "$host_arch" == "aarch64" || "$host_arch" == "arm64" ) ]]; then
  qemu_args=(-enable-kvm "${qemu_args[@]}")
fi

exec qemu-system-aarch64 "${qemu_args[@]}"
EOF
chmod +x "$out/start-qemu.sh"

mkdir -p "$out/scripts"
cp "$TEMPLATE_ROOT/scripts/init-urma-env.sh" "$out/scripts/init-urma-env.sh"
cp "$TEMPLATE_ROOT/scripts/check-urma-env.sh" "$out/scripts/check-urma-env.sh"
cp "$TEMPLATE_ROOT/scripts/run-poc.sh" "$out/scripts/run-poc.sh"
chmod +x "$out/scripts/"*.sh
cp "$out/artifacts/module-load-order.txt" "$out/scripts/module-load-order.txt"

cat > "$out/README.md" <<EOF
# BrainAFK openEuler URMA KASAN QEMU Runtime

- Kernel commit: ${KERNEL_COMMIT:-unknown}
- Architecture: arm64
- Launcher: start-qemu.sh
- Rootfs/initramfs: rootfs.cpio
- Simulator: modules/urma_sim.ko
- ABI ID: $(cat "$out/artifacts/abi-id.txt")
- Kmod SDK: sdk/olk_urma_kmod_sdk
- UMDK sample overlay included: $INCLUDE_UMDK_OVERLAY

When INCLUDE_UMDK_OVERLAY=1:
- UMDK UMS: modules/ums.ko
- UMDK userspace payload: rootfs usr/bin/urma_admin and usr/lib64/liburma*.so

This directory is the slim runtime output from the euler_urma_kasan_qemu preset.
The full kernel O= build tree is not part of the slim runtime root; a separate
SDK export is available under sdk/olk_urma_kmod_sdk for external module builds.
UMS is built and loaded for module coverage only; this QEMU simulator does not
validate real UB hardware acceleration or transparent TCP data-path performance.
EOF

find "$out/modules" -maxdepth 1 -type f -name '*.ko' -printf '%f\n' \
  | sort > "$out/artifacts/module-list.txt"

if [[ "$KEEP_KERNEL_BUILD" != "1" ]]; then
  rm -rf "$kernel_build"
fi
rm -rf "$rootfs" "$sim_build" "$ums_build"
