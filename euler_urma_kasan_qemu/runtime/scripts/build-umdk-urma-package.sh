#!/usr/bin/env bash
set -euo pipefail

cat >&2 <<'MSG'
This helper builds the UMDK URMA userspace package consumed by the
euler_urma_kasan_qemu runtime. It runs UMDK's Bazel packaging flow, keeps Bazel
downloads/build cache outside the source tree when requested, and verifies the
resulting package contains AArch64 ELF payloads.

The UMDK checkout must already be usable for its arm64 Bazel build. In
particular, UMDK's --config=arm64 sets ARM64 compile flags but does not by
itself define a complete cross C/C++ toolchain for every host.
MSG

: "${UMDK_REPO_PATH:?set UMDK_REPO_PATH to the UMDK checkout}"
: "${BUILD_WORKSPACE:=/tmp/brainafk-umdk-urma-package-build}"
: "${UMDK_URMA_BAZEL_ARGS:=--config=release --config=arm64 --cpu=aarch64 --define=build_udma=true --action_env=CC=aarch64-linux-gnu-gcc --repo_env=CC=aarch64-linux-gnu-gcc}"
: "${UMDK_BAZEL_CACHE_DIR:=$BUILD_WORKSPACE/bazel-cache}"
: "${UMDK_PACKAGE_SOURCE_COPY:=1}"
: "${UMDK_PACKAGE_OUTPUT_DIR:=$BUILD_WORKSPACE/packages}"

source_root="$UMDK_REPO_PATH/src"
source_workspace="$source_root/urma"
workspace="$source_workspace"
if [[ "$UMDK_PACKAGE_SOURCE_COPY" == "1" ]]; then
  workspace="$BUILD_WORKSPACE/umdk-src/src/urma"
fi

if [[ ! -x "$source_workspace/urma_bazel.sh" ]]; then
  echo "missing executable UMDK Bazel helper: $source_workspace/urma_bazel.sh" >&2
  exit 1
fi

mkdir -p "$BUILD_WORKSPACE" "$UMDK_BAZEL_CACHE_DIR/disk" "$UMDK_BAZEL_CACHE_DIR/repository" "$UMDK_PACKAGE_OUTPUT_DIR"
if [[ "$UMDK_PACKAGE_SOURCE_COPY" == "1" ]]; then
  rm -rf "$BUILD_WORKSPACE/umdk-src"
  mkdir -p "$BUILD_WORKSPACE/umdk-src"
  cp -a "$source_root" "$BUILD_WORKSPACE/umdk-src/src"
fi

if [[ ! -x "$workspace/urma_bazel.sh" ]]; then
  echo "missing executable UMDK Bazel helper: $workspace/urma_bazel.sh" >&2
  exit 1
fi

bazel_major="$(bazel version 2>/dev/null | sed -n 's/^Build label: \([0-9][0-9]*\)\..*/\1/p' | head -n 1)"
if [[ -f "$workspace/.bazelrc" && -n "$bazel_major" && "$bazel_major" -lt 6 ]]; then
  sed -i '/^[[:space:]]*common[[:space:]]\+--enable_bzlmod=false[[:space:]]*$/d' "$workspace/.bazelrc"
fi

if [[ "$UMDK_PACKAGE_SOURCE_COPY" == "1" ]]; then
  sed -i \
    's/^extern const urma_provider_ops_t g_udma_provider_ops;$/extern urma_provider_ops_t g_udma_provider_ops;/' \
    "$workspace/hw/udma/udma_u_ops.h"
  sed -i \
    's/^const urma_provider_ops_t g_udma_provider_ops =/urma_provider_ops_t g_udma_provider_ops =/' \
    "$workspace/hw/udma/udma_u_ops.c"
  sed -i \
    's/udma_u_create_base_jfc_ex(ctx, &cfg_ex->base_cfg, cfg_ex->jfc_mode, NULL)/udma_u_create_base_jfc_ex(ctx, \&cfg_ex->base_cfg, cfg_ex->jfc_mode, 0)/' \
    "$workspace/hw/udma/udma_u_ctl.c"
fi

before_list="$(mktemp)"
after_list="$(mktemp)"
trap 'rm -f "$before_list" "$after_list"' EXIT

find "$workspace" -maxdepth 1 -type f -name 'urma-bazel-*.tar.gz' -print | sort >"$before_list"

read -r -a bazel_args <<<"$UMDK_URMA_BAZEL_ARGS"
(
  cd "$workspace"
  ./urma_bazel.sh compile \
    "${bazel_args[@]}" \
    --disk_cache="$UMDK_BAZEL_CACHE_DIR/disk" \
    --repository_cache="$UMDK_BAZEL_CACHE_DIR/repository"
)

find "$workspace" -maxdepth 1 -type f -name 'urma-bazel-*.tar.gz' -print | sort >"$after_list"
package="$(comm -13 "$before_list" "$after_list" | tail -n 1)"
if [[ -z "$package" ]]; then
  package="$(find "$workspace" -maxdepth 1 -type f -name 'urma-bazel-*.tar.gz' -printf '%T@ %p\n' |
    sort -nr | awk 'NR == 1 {print $2}')"
fi

if [[ -z "$package" || ! -f "$package" ]]; then
  echo "UMDK Bazel build did not produce an urma-bazel-*.tar.gz package" >&2
  exit 1
fi

stable_package="$UMDK_PACKAGE_OUTPUT_DIR/$(basename "$package")"
cp "$package" "$stable_package"
package="$stable_package"

tmp="$(mktemp -d)"
trap 'rm -f "$before_list" "$after_list"; rm -rf "$tmp"' EXIT
tar -xzf "$package" -C "$tmp"

required=(
  "rootfs/usr/bin/urma_admin"
  "rootfs/usr/lib64/liburma.so"
  "rootfs/usr/lib64/liburma_common.so"
  "rootfs/usr/lib64/libtpsa.so"
  "rootfs/usr/lib64/urma/liburma-udma.so"
  "rootfs/usr/lib64/urma/liburma_ubagg.so"
)
for rel in "${required[@]}"; do
  if [[ ! -e "$tmp/$rel" ]]; then
    echo "UMDK package missing required path: $rel" >&2
    exit 1
  fi
done

if ! readelf -h "$tmp/rootfs/usr/bin/urma_admin" | grep -q 'Machine:.*AArch64'; then
  echo "UMDK package is not AArch64: rootfs/usr/bin/urma_admin" >&2
  exit 1
fi

printf '%s\n' "$package"
