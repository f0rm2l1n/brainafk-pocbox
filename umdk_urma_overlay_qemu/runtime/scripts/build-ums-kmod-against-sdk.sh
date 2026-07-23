#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$script_dir/_common.sh"

: "${UMDK_REPO_PATH:?set UMDK_REPO_PATH}"
: "${URMA_KMOD_SDK_PATH:?set URMA_KMOD_SDK_PATH}"
: "${OUTPUT_ROOT:?set OUTPUT_ROOT}"
: "${BUILD_WORKSPACE:=/tmp/brainafk-umdk-ums-kmod-build}"
: "${EXPECTED_ABI_ID:=}"
: "${BUILDER_IMAGE_TAG:=brainafk-euler-urma-kasan-builder:latest}"

require_dir "$UMDK_REPO_PATH/src/usock/ums/kmod/ums" "UMDK UMS kmod source"
require_dir "$URMA_KMOD_SDK_PATH/kernel-source" "SDK kernel-source"
require_dir "$URMA_KMOD_SDK_PATH/kernel-build" "SDK kernel-build"
assert_expected_abi "$URMA_KMOD_SDK_PATH" "$EXPECTED_ABI_ID"

base_runtime_root="$(find_euler_urma_runtime_resource_root)"
builder_dockerfile="$base_runtime_root/builder/Dockerfile"
require_file "$builder_dockerfile" "base builder Dockerfile"

mkdir -p "$OUTPUT_ROOT" "$BUILD_WORKSPACE"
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
  -f "$builder_dockerfile" \
  "$(dirname "$builder_dockerfile")" >/dev/null
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e "UMDK_REPO_PATH=/umdk-src" \
  -e "URMA_KMOD_SDK_PATH=/sdk" \
  -e "OUTPUT_ROOT=/out" \
  -e "BUILD_WORKSPACE=/work" \
  -e "EXPECTED_ABI_ID=$EXPECTED_ABI_ID" \
  -v "$UMDK_REPO_PATH:/umdk-src:ro" \
  -v "$URMA_KMOD_SDK_PATH:/sdk" \
  -v "$OUTPUT_ROOT:/out" \
  -v "$BUILD_WORKSPACE:/work" \
  -v "$script_dir:/scripts:ro" \
  "$BUILDER_IMAGE_TAG" \
  bash /scripts/docker-build-ums-kmod.sh >/dev/null

require_file "$OUTPUT_ROOT/modules/ums.ko" "built ums.ko"
printf '%s\n' "$OUTPUT_ROOT/modules/ums.ko"
