#!/usr/bin/env bash
set -euo pipefail

# Clone and build the latest openEuler OLK-6.6 URMA kernel + UMDK hybrid runtime
# without storing kernel or UMDK source trees in this Git repository.

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
work_root="${BUILD_WORK_ROOT:-$repo_root/artifacts/source-build}"
olk_url="${OLK_GIT_URL:-https://gitee.com/openeuler/kernel.git}"
olk_branch="${OLK_GIT_BRANCH:-OLK-6.6}"
umdk_url="${UMDK_GIT_URL:-https://atomgit.com/openeuler/umdk.git}"
umdk_branch="${UMDK_GIT_BRANCH:-master}"

olk_repo="${OLK_REPO_PATH:-$work_root/kernel}"
umdk_repo="${UMDK_REPO_PATH:-$work_root/umdk}"
base_out="${URMA_BASE_OUT:-$work_root/base-runtime}"
overlay_out="${URMA_OVERLAY_OUT:-$work_root/overlay-runtime}"

mkdir -p "$work_root" "$base_out" "$overlay_out"

if [ ! -d "$olk_repo/.git" ]; then
  echo "cloning openEuler kernel ($olk_branch) from $olk_url ..." >&2
  git clone --depth 1 --branch "$olk_branch" "$olk_url" "$olk_repo"
fi

if [ ! -d "$umdk_repo/.git" ]; then
  echo "cloning UMDK ($umdk_branch) from $umdk_url ..." >&2
  git clone --depth 1 --branch "$umdk_branch" "$umdk_url" "$umdk_repo"
fi

# Stage 1: Build openEuler OLK-6.6 ARM64 KASAN base runtime + olk_urma_kmod_sdk
PROJECT_REPO_PATH="$olk_repo" \
OUTPUT_ROOT="$base_out" \
INCLUDE_UMDK_OVERLAY=0 \
  "$repo_root/runtime/scripts/build-urma-runtime.sh"

# Stage 2: Build UMDK userspace payload + ums.ko overlay against olk_urma_kmod_sdk
UMDK_REPO_PATH="$umdk_repo" \
URMA_RUNTIME_BUNDLE_PATH="$base_out" \
URMA_KMOD_SDK_PATH="$base_out/sdk/olk_urma_kmod_sdk" \
OUTPUT_ROOT="$overlay_out" \
  "$repo_root/runtime/scripts/build-umdk-full-payload.sh"

# Stage 3: Materialize 2 isolated QEMU slots from the built hybrid runtime
URMA_BASE_RUNTIME_DIR="$base_out" \
URMA_OVERLAY_RUNTIME_DIR="$overlay_out" \
  "$script_dir/setup-devices.sh"
