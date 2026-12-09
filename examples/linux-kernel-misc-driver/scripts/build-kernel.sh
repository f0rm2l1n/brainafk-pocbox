#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
kernel_version="6.6.139"
default_url="https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-${kernel_version}.tar.xz"
kernel_url="${KERNEL_SOURCE_URL:-$default_url}"
kernel_tarball="${KERNEL_TARBALL:-$repo_root/artifacts/downloads/linux-${kernel_version}.tar.xz}"

if [ ! -s "$kernel_tarball" ]; then
  mkdir -p "$(dirname "$kernel_tarball")"
  echo "downloading Linux $kernel_version from $kernel_url ..." >&2
  curl -fL --retry 3 -o "$kernel_tarball.tmp" "$kernel_url"
  mv -f "$kernel_tarball.tmp" "$kernel_tarball"
fi

build_tmp="$(mktemp -d)"
trap 'rm -rf "$build_tmp"' EXIT

tar -xf "$kernel_tarball" --strip-components=1 -C "$build_tmp"
cp "$repo_root/runtime/kernel.config" "$build_tmp/.config"

make -C "$build_tmp" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- olddefconfig
make -C "$build_tmp" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" Image modules_prepare

mod_tmp="$build_tmp/.vuln_misc_build"
mkdir -p "$mod_tmp"
cp "$repo_root/src/vuln_misc.c" "$repo_root/src/zhongjing_sec_vuln_ioctl.h" "$mod_tmp/"
printf 'obj-m += vuln_misc.o\n' > "$mod_tmp/Makefile"
make -C "$build_tmp" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KBUILD_MODPOST_WARN=1 M="$mod_tmp" modules

xz -c "$build_tmp/arch/arm64/boot/Image" > "$repo_root/runtime/Image.xz.tmp"
mv -f "$repo_root/runtime/Image.xz.tmp" "$repo_root/runtime/Image.xz"
cp "$mod_tmp/vuln_misc.ko" "$repo_root/payloads/vuln_misc.ko"
(cd "$repo_root" && sha256sum runtime/rootfs.cpio.xz runtime/Image.xz payloads/vuln_misc.ko > ASSET_SHA256SUMS)

echo "kernel-build=ok"
