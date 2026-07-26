#!/usr/bin/env bash
set -euo pipefail

cat >&2 <<'MSG'
This script is the operator-facing build hook for the euler_urma_kasan_qemu
preset. Phase2 runs it automatically through Docker; users should only need to
select the preset environment.

Expected final runtime layout:
  start-qemu.sh or run-qemu.sh
  rootfs.cpio or initramfs.cpio
  build/arch/arm64/boot/Image or Image
  build/vmlinux or vmlinux
  modules/{ubcore,uburma,ubagg,udma,ipourma,sentry_urma_comm,urma_sim,ums}.ko
  sdk/olk_urma_kmod_sdk/{kernel-source,kernel-build,abi-manifest.env}

The Docker builder compiles the kernel in a separate O= build directory with
the project checkout mounted read-only, compiles the out-of-tree simulator and
optionally the UMDK UMS kernel module against that tree, creates a minimal
initramfs, and exports slim runtime artifacts plus a kernel-module SDK.

The simulator registers one synthetic ubcore provider named brainafk_urma0. It
is only a basic uburma entrypoint simulator; UDMA hardware, SVA and DMA data
movement remain unsupported unless the source is extended and health output
proves otherwise.

UMDK userspace is consumed from a UMDK Bazel package rootfs. Set
UMDK_URMA_PACKAGE_PATH to reuse an existing urma-bazel-*.tar.gz. If unset, the
builder searches UMDK_REPO_PATH/src/urma for the newest package. Set
UMDK_RUNTIME_SYSROOT_PATH when runtime dependencies such as AArch64 libnl3 are
not available in the builder cross sysroot.

Set INCLUDE_UMDK_OVERLAY=0 to publish only the URMA base runtime and SDK. That
mode is the preferred producer for UMDK overlay environments because it avoids
binding the base platform to one UMDK checkout.

Do not copy the full kernel build tree into the slim runtime root. The SDK
export is a separate ABI-bound artifact used only for external module builds.
MSG

: "${TEMPLATE_ROOT:?}"
: "${PROJECT_REPO_PATH:?}"
: "${BUILD_WORKSPACE:?}"
: "${OUTPUT_ROOT:?}"
: "${BUILDER_IMAGE_TAG:=brainafk-euler-urma-kasan-builder:latest}"
: "${INCLUDE_UMDK_OVERLAY:=1}"

if [[ "$INCLUDE_UMDK_OVERLAY" == "1" ]]; then
  : "${UMDK_REPO_PATH:?set UMDK_REPO_PATH to the UMDK checkout that contains src/usock/ums/kmod/ums, or set INCLUDE_UMDK_OVERLAY=0}"
fi

docker_args=(
  --rm
  -e "HOME=/tmp"
  -e "XDG_CACHE_HOME=/tmp/.cache"
  -e "TEMPLATE_ROOT=/template"
  -e "PROJECT_REPO_PATH=/src"
  -e "UMDK_REPO_PATH=${UMDK_REPO_PATH:+/umdk-src}"
  -e "BUILD_WORKSPACE=/work"
  -e "OUTPUT_ROOT=/out"
  -e "KERNEL_COMMIT=${KERNEL_COMMIT:-}"
  -e "ABI_ID=${ABI_ID:-}"
  -e "JOBS=${JOBS:-nproc}"
  -e "BUILD_ALL_KERNEL_MODULES=${BUILD_ALL_KERNEL_MODULES:-0}"
  -e "REUSE_KERNEL_BUILD=${REUSE_KERNEL_BUILD:-0}"
  -e "KEEP_KERNEL_BUILD=${KEEP_KERNEL_BUILD:-${REUSE_KERNEL_BUILD:-0}}"
  -e "INCLUDE_UMDK_OVERLAY=$INCLUDE_UMDK_OVERLAY"
  -v "$PROJECT_REPO_PATH:/src:ro"
  -v "$BUILD_WORKSPACE:/work"
  -v "$OUTPUT_ROOT:/out"
  -v "$TEMPLATE_ROOT:/template:ro"
)

if [[ -n "${UMDK_REPO_PATH:-}" ]]; then
  docker_args+=(-v "$UMDK_REPO_PATH:/umdk-src:ro")
fi

if [[ -n "${UMDK_URMA_PACKAGE_PATH:-}" ]]; then
  docker_args+=(
    -e "UMDK_URMA_PACKAGE_PATH=/umdk-urma-package.tar.gz"
    -v "$UMDK_URMA_PACKAGE_PATH:/umdk-urma-package.tar.gz:ro"
  )
fi

if [[ -n "${UMDK_RUNTIME_SYSROOT_PATH:-}" ]]; then
  docker_args+=(
    -e "UMDK_RUNTIME_SYSROOT_PATH=/umdk-runtime-sysroot"
    -v "$UMDK_RUNTIME_SYSROOT_PATH:/umdk-runtime-sysroot:ro"
  )
fi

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
  -t "$BUILDER_IMAGE_TAG" \
  -f "$TEMPLATE_ROOT/builder/Dockerfile" \
  "$TEMPLATE_ROOT"
docker run --user "$(id -u):$(id -g)" "${docker_args[@]}" \
  "$BUILDER_IMAGE_TAG" \
  bash /template/scripts/docker-build-urma-runtime.sh
