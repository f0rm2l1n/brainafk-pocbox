#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$script_dir/_common.sh"

: "${UMDK_REPO_PATH:?set UMDK_REPO_PATH to the UMDK checkout under test}"
: "${URMA_RUNTIME_BUNDLE_PATH:?set URMA_RUNTIME_BUNDLE_PATH to the prebuilt URMA QEMU runtime}"
: "${URMA_KMOD_SDK_PATH:?set URMA_KMOD_SDK_PATH to sdk/olk_urma_kmod_sdk from the matching runtime}"
: "${OUTPUT_ROOT:?set OUTPUT_ROOT to the overlay runtime output directory}"
: "${BUILD_WORKSPACE:=/tmp/brainafk-umdk-urma-overlay-build}"
: "${EXPECTED_ABI_ID:=}"
: "${BUILDER_IMAGE_TAG:=brainafk-euler-urma-kasan-builder:latest}"

mkdir -p "$BUILD_WORKSPACE" "$OUTPUT_ROOT"

full_payload_log="$BUILD_WORKSPACE/umdk-full-payload.log"
UMDK_REPO_PATH="$UMDK_REPO_PATH" \
BUILDER_IMAGE_TAG="$BUILDER_IMAGE_TAG" \
BUILD_WORKSPACE="$BUILD_WORKSPACE/umdk-full-payload" \
UMDK_FULL_PAYLOAD_OUTPUT_DIR="$BUILD_WORKSPACE/packages" \
"$script_dir/build-umdk-full-payload.sh" 2>&1 | tee "$full_payload_log"
full_payload="$(tail -n 1 "$full_payload_log")"
require_file "$full_payload" "UMDK full source payload"

ums_kmod_log="$BUILD_WORKSPACE/ums-kmod.log"
UMDK_REPO_PATH="$UMDK_REPO_PATH" \
URMA_KMOD_SDK_PATH="$URMA_KMOD_SDK_PATH" \
EXPECTED_ABI_ID="$EXPECTED_ABI_ID" \
BUILDER_IMAGE_TAG="$BUILDER_IMAGE_TAG" \
BUILD_WORKSPACE="$BUILD_WORKSPACE/ums-kmod" \
OUTPUT_ROOT="$BUILD_WORKSPACE/ums-kmod-out" \
"$script_dir/build-ums-kmod-against-sdk.sh" 2>&1 | tee "$ums_kmod_log"
ums_ko="$(tail -n 1 "$ums_kmod_log")"
require_file "$ums_ko" "UMS kernel module"

runtime_sysroot="${UMDK_RUNTIME_SYSROOT_PATH:-}"
if [[ -z "$runtime_sysroot" ]]; then
  runtime_sysroot="$BUILD_WORKSPACE/aarch64-runtime-sysroot"
  mkdir -p "$runtime_sysroot"
  docker run --rm \
    --user "$(id -u):$(id -g)" \
    -v "$runtime_sysroot:/out" \
    "$BUILDER_IMAGE_TAG" \
    bash -lc '
      set -euo pipefail
      mkdir -p /out/lib /out/usr/lib /out/usr/aarch64-linux-gnu
      cp -a /lib/aarch64-linux-gnu /out/lib/ 2>/dev/null || true
      cp -a /usr/lib/aarch64-linux-gnu /out/usr/lib/ 2>/dev/null || true
      cp -a /usr/aarch64-linux-gnu/lib /out/usr/aarch64-linux-gnu/ 2>/dev/null || true
    ' >/dev/null
fi

UMS_KO_PATH="$ums_ko" \
UMDK_FULL_PAYLOAD_PATH="$full_payload" \
URMA_RUNTIME_BUNDLE_PATH="$URMA_RUNTIME_BUNDLE_PATH" \
URMA_KMOD_SDK_PATH="$URMA_KMOD_SDK_PATH" \
EXPECTED_ABI_ID="$EXPECTED_ABI_ID" \
UMDK_RUNTIME_SYSROOT_PATH="$runtime_sysroot" \
BUILD_WORKSPACE="$BUILD_WORKSPACE/rootfs-overlay" \
OUTPUT_ROOT="$OUTPUT_ROOT" \
"$script_dir/assemble-overlay-rootfs.sh"

printf '%s\n' "$OUTPUT_ROOT"
