#!/usr/bin/env bash
set -euo pipefail

required_envs=(
  TEMPLATE_ROOT
  PROJECT_REPO_PATH
  BUILD_WORKSPACE
  OUTPUT_ROOT
  BUILDER_IMAGE_TAG
  RUNTIME_IMAGE_TAG
  KERNEL_VERSION
)

for key in "${required_envs[@]}"; do
  if [[ -z "${!key:-}" ]]; then
    echo "Missing required environment variable: $key" >&2
    exit 64
  fi
done

command -v docker >/dev/null 2>&1 || {
  echo "docker is required" >&2
  exit 127
}

template_root="$(cd "$TEMPLATE_ROOT" && pwd)"
project_repo_path="$(cd "$PROJECT_REPO_PATH" && pwd)"
build_workspace="$(mkdir -p "$BUILD_WORKSPACE" && cd "$BUILD_WORKSPACE" && pwd)"
output_root="$(mkdir -p "$OUTPUT_ROOT" && cd "$OUTPUT_ROOT" && pwd)"
jobs="${JOBS:-2}"
host_uid="$(id -u)"
host_gid="$(id -g)"
brainafk_source_build_args=()
for key in \
  BRAINAFK_APT_UBUNTU \
  BRAINAFK_APT_UBUNTU_PORTS \
  BRAINAFK_APT_DEBIAN \
  BRAINAFK_APT_DEBIAN_SECURITY \
  BRAINAFK_PIP \
  BRAINAFK_PIP_TRUSTED_HOST \
  BRAINAFK_NPM \
  BRAINAFK_GO; do
  value="${!key:-}"
  if [[ -n "$value" ]]; then
    brainafk_source_build_args+=(--build-arg "$key=$value")
  fi
done

docker build \
  "${brainafk_source_build_args[@]}" \
  -f "$template_root/toolchain.Dockerfile" \
  -t "$BUILDER_IMAGE_TAG" \
  "$template_root"

docker tag "$BUILDER_IMAGE_TAG" "$RUNTIME_IMAGE_TAG"

docker run --rm \
  --user "$host_uid:$host_gid" \
  -e HOME=/tmp \
  -e XDG_CACHE_HOME=/tmp/.cache \
  -v "$project_repo_path:/src:ro" \
  -v "$build_workspace:/work" \
  -v "$output_root:/out" \
  -v "$template_root:/template:ro" \
  -e KERNEL_VERSION="$KERNEL_VERSION" \
  -e TARGET_SUBPATH="${TARGET_SUBPATH:-.}" \
  -e SOURCE_SNAPSHOT_SHA256="${SOURCE_SNAPSHOT_SHA256:-}" \
  -e JOBS="$jobs" \
  "$BUILDER_IMAGE_TAG" \
  bash -lc '
set -euo pipefail

set_kconfig() {
  local file="$1"
  local key="$2"
  local value="$3"
  if grep -q "^${key}=" "$file"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "$file"
  elif grep -q "^# ${key} is not set" "$file"; then
    sed -i "s|^# ${key} is not set|${key}=${value}|" "$file"
  else
    echo "${key}=${value}" >>"$file"
  fi
}

enable_kconfig() {
  set_kconfig "$1" "$2" "y"
}

disable_kconfig() {
  local file="$1"
  local key="$2"
  if grep -q "^${key}=" "$file"; then
    sed -i "s|^${key}=.*|# ${key} is not set|" "$file"
  elif ! grep -q "^# ${key} is not set" "$file"; then
    echo "# ${key} is not set" >>"$file"
  fi
}

linux_src=/src
work_root=/work
out=/out
template=/template
source_copy="$work_root/source"
build_dir="$work_root/kernel-build"
rootfs_staging="$work_root/rootfs"
smoke_log="$out/logs/smoke-test.log"

rm -rf "$source_copy" "$build_dir" "$rootfs_staging"
mkdir -p \
  "$source_copy" \
  "$build_dir" \
  "$rootfs_staging" \
  "$out/build/arch/x86/boot" \
  "$out/artifacts" \
  "$out/logs" \
  "$out/scripts"

rsync -a --delete "$linux_src"/ "$source_copy"/

if [[ -f "$source_copy/.config" ]]; then
  cp "$source_copy/.config" "$work_root/baseline.config"
  make -C "$source_copy" ARCH=x86_64 mrproper
  cp "$work_root/baseline.config" "$build_dir/.config"
else
  make -C "$source_copy" O="$build_dir" ARCH=x86_64 defconfig
fi

kconfig="$build_dir/.config"
enable_kconfig "$kconfig" CONFIG_KASAN
enable_kconfig "$kconfig" CONFIG_KASAN_INLINE
enable_kconfig "$kconfig" CONFIG_KASAN_MULTI_SHOT
enable_kconfig "$kconfig" CONFIG_DEBUG_INFO
enable_kconfig "$kconfig" CONFIG_DEBUG_INFO_DWARF4
disable_kconfig "$kconfig" CONFIG_DEBUG_INFO_BTF
enable_kconfig "$kconfig" CONFIG_FRAME_POINTER
enable_kconfig "$kconfig" CONFIG_SLUB_DEBUG
enable_kconfig "$kconfig" CONFIG_DEBUG_FS
enable_kconfig "$kconfig" CONFIG_BLK_DEV_INITRD
enable_kconfig "$kconfig" CONFIG_DEVTMPFS
enable_kconfig "$kconfig" CONFIG_DEVTMPFS_MOUNT
enable_kconfig "$kconfig" CONFIG_TMPFS
enable_kconfig "$kconfig" CONFIG_TMPFS_POSIX_ACL
enable_kconfig "$kconfig" CONFIG_PACKET
enable_kconfig "$kconfig" CONFIG_UNIX
enable_kconfig "$kconfig" CONFIG_INET
enable_kconfig "$kconfig" CONFIG_IPV6
enable_kconfig "$kconfig" CONFIG_NAMESPACES
enable_kconfig "$kconfig" CONFIG_USER_NS
enable_kconfig "$kconfig" CONFIG_NET_NS
enable_kconfig "$kconfig" CONFIG_UTS_NS
enable_kconfig "$kconfig" CONFIG_PID_NS
enable_kconfig "$kconfig" CONFIG_IPC_NS
enable_kconfig "$kconfig" CONFIG_AF_RXRPC
enable_kconfig "$kconfig" CONFIG_AF_RXRPC_IPV6
disable_kconfig "$kconfig" CONFIG_RANDOMIZE_BASE

make -C "$source_copy" O="$build_dir" ARCH=x86_64 olddefconfig </dev/null
make -C "$source_copy" O="$build_dir" ARCH=x86_64 -j"$JOBS" bzImage vmlinux

cp "$build_dir/.config" "$out/artifacts/kernel.config"
cp "$build_dir/arch/x86/boot/bzImage" "$out/build/arch/x86/boot/bzImage"
cp "$build_dir/vmlinux" "$out/build/vmlinux"

mkdir -p \
  "$rootfs_staging/bin" \
  "$rootfs_staging/dev" \
  "$rootfs_staging/etc" \
  "$rootfs_staging/proc" \
  "$rootfs_staging/root" \
  "$rootfs_staging/run" \
  "$rootfs_staging/sys" \
  "$rootfs_staging/tmp" \
  "$rootfs_staging/usr/bin" \
  "$rootfs_staging/usr/sbin"
cp /bin/busybox "$rootfs_staging/bin/busybox"
for applet in $(/bin/busybox --list); do
  [[ "$applet" == "busybox" ]] && continue
  ln -sf /bin/busybox "$rootfs_staging/bin/$applet"
done
install -m 0755 "$template/rootfs/init" "$rootfs_staging/init"
mkdir -p "$rootfs_staging/opt/brainafk/rxgk-lab"
python3 "$template/scripts/generate-rxgk-lab-assets.py" \
  "$rootfs_staging/opt/brainafk/rxgk-lab"
cc -O2 -static -Wall -Wextra \
  -o "$rootfs_staging/opt/brainafk/rxgk-lab/bin/rxgk-load-keys" \
  "$template/scripts/rxgk-load-keys.c"
strip -s "$rootfs_staging/opt/brainafk/rxgk-lab/bin/rxgk-load-keys" || true
install -m 0644 "$template/scripts/rxgk-load-keys.c" \
  "$rootfs_staging/opt/brainafk/rxgk-lab/rxgk-load-keys.c"
cat >"$rootfs_staging/etc/passwd" <<EOF
root:x:0:0:root:/root:/bin/sh
EOF
cat >"$rootfs_staging/etc/group" <<EOF
root:x:0:
EOF
cat >"$rootfs_staging/etc/mdev.conf" <<EOF
# minimal mdev config
EOF
(cd "$rootfs_staging" && find . -print0 | cpio --null -o --quiet --format=newc >"$out/rootfs.cpio")

install -m 0755 "$template/scripts/build-poc-initramfs.sh" "$out/scripts/build-poc-initramfs.sh"
install -m 0755 "$template/scripts/run-poc.sh" "$out/scripts/run-poc.sh"
install -m 0755 "$template/scripts/smoke-test.sh" "$out/scripts/smoke-test.sh"

cat >"$out/start-qemu.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail

runtime_root="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
kernel_image="\$runtime_root/build/arch/x86/boot/bzImage"
initramfs="\$runtime_root/rootfs.cpio"
qemu_bin="\${QEMU_BIN:-qemu-system-x86_64}"
memory="\${QEMU_MEMORY:-2G}"
smp="\${QEMU_SMP:-2}"
serial_log=""
timeout_seconds=""
extra_append="\${QEMU_APPEND_EXTRA:-selinux=0}"
use_kvm=1

while [[ \$# -gt 0 ]]; do
  case "\$1" in
    --initramfs)
      initramfs="\$2"
      shift 2
      ;;
    --append)
      extra_append="\${extra_append} \${2}"
      shift 2
      ;;
    --serial-log)
      serial_log="\$2"
      shift 2
      ;;
    --qemu-bin)
      qemu_bin="\$2"
      shift 2
      ;;
    --timeout)
      timeout_seconds="\$2"
      shift 2
      ;;
    --no-kvm)
      use_kvm=0
      shift
      ;;
    *)
      echo "Unknown argument: \$1" >&2
      exit 64
      ;;
  esac
done

append="console=ttyS0 earlyprintk=serial loglevel=7 nokaslr panic=1 oops=panic kasan_multi_shot=1 \${extra_append}"
cmd=(
  "\$qemu_bin"
  -m "\$memory"
  -smp "\$smp"
  -nographic
  -no-reboot
  -kernel "\$kernel_image"
  -initrd "\$initramfs"
  -append "\$append"
)

if [[ "\$use_kvm" == "1" && -r /dev/kvm && -w /dev/kvm ]]; then
  cmd=("\$qemu_bin" -enable-kvm "\${cmd[@]:1}")
fi

if [[ -n "\$serial_log" ]]; then
  mkdir -p "\$(dirname "\$serial_log")"
  if [[ -n "\$timeout_seconds" ]]; then
    timeout --foreground "\$timeout_seconds" "\${cmd[@]}" | tee "\$serial_log"
  else
    "\${cmd[@]}" | tee "\$serial_log"
  fi
else
  if [[ -n "\$timeout_seconds" ]]; then
    timeout --foreground "\$timeout_seconds" "\${cmd[@]}"
  else
    exec "\${cmd[@]}"
  fi
fi
EOF
chmod +x "$out/start-qemu.sh"

if "$out/start-qemu.sh" --timeout 25 --serial-log "$smoke_log" --no-kvm >/dev/null 2>&1; then
  true
fi
grep -q "BrainAFK Linux 7.0-rc3 RxRPC KASAN initramfs ready" "$smoke_log"
'
