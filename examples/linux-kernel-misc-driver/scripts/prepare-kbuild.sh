#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
shared_dir="$repo_root/artifacts/shared"
kbuild_dir="$shared_dir/kbuild"
download_dir="$repo_root/artifacts/downloads"
kernel_version="6.6.139"
default_url="https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-${kernel_version}.tar.xz"
kernel_url="${KERNEL_SOURCE_URL:-$default_url}"
kernel_tarball="${KERNEL_TARBALL:-$download_dir/linux-${kernel_version}.tar.xz}"
container_name="${POCENV_CONTAINER_NAME:-pocenv-external-linux-host}"

test -s "$repo_root/runtime/kernel.config" || {
  echo "missing runtime/kernel.config" >&2
  exit 2
}

if [ -x "$kbuild_dir/scripts/mod/modpost" ] && [ -s "$kbuild_dir/include/generated/autoconf.h" ]; then
  echo "kbuild=ok (already prepared at $kbuild_dir)"
  exit 0
fi

if [ ! -s "$kernel_tarball" ]; then
  mkdir -p "$download_dir"
  echo "downloading Linux $kernel_version from $kernel_url ..." >&2
  curl -fL --retry 3 -o "$kernel_tarball.tmp" "$kernel_url"
  mv -f "$kernel_tarball.tmp" "$kernel_tarball"
fi

rm -rf "$kbuild_dir"
mkdir -p "$kbuild_dir"
tar -xf "$kernel_tarball" --strip-components=1 -C "$kbuild_dir"
cp "$repo_root/runtime/kernel.config" "$kbuild_dir/.config"

if docker ps --format '{{.Names}}' | grep -qx "$container_name"; then
  container_image="$(docker inspect --format '{{.Config.Image}}' "$container_name")"
  docker run --rm --entrypoint make -v "$kbuild_dir:/kbuild" -w /kbuild "$container_image" \
    ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" modules_prepare
else
  make -C "$kbuild_dir" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" modules_prepare
fi

echo "kbuild=ok path=$kbuild_dir"
