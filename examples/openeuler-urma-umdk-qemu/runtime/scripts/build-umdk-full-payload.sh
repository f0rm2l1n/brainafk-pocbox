#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Zhongjing Security Team
# SPDX-License-Identifier: LicenseRef-Zhongjing-PocBox-Customer-Collaboration-1.0
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$script_dir/_common.sh"

: "${UMDK_REPO_PATH:?set UMDK_REPO_PATH}"
: "${BUILD_WORKSPACE:=/tmp/brainafk-umdk-full-payload-build}"
: "${UMDK_FULL_PAYLOAD_BUILDER_IMAGE_TAG:=brainafk-umdk-full-payload-builder:latest}"
: "${UMDK_FULL_PAYLOAD_OUTPUT_DIR:=$BUILD_WORKSPACE/packages}"
: "${UMDK_FULL_PAYLOAD_REQUIRE_CAM:=0}"

require_dir "$UMDK_REPO_PATH/src/cam" "UMDK src/cam"
require_dir "$UMDK_REPO_PATH/src/ulock" "UMDK src/ulock"
require_dir "$UMDK_REPO_PATH/src/urma" "UMDK src/urma"
require_dir "$UMDK_REPO_PATH/src/urpc" "UMDK src/urpc"
require_dir "$UMDK_REPO_PATH/src/usock" "UMDK src/usock"

builder_dockerfile="$script_dir/../builder/Dockerfile"
require_file "$builder_dockerfile" "UMDK full payload builder Dockerfile"

mkdir -p "$BUILD_WORKSPACE" "$UMDK_FULL_PAYLOAD_OUTPUT_DIR"

stage_root="$BUILD_WORKSPACE/full-payload"
payload_root="$stage_root/rootfs"
payload_artifacts="$stage_root/artifacts"
docker_work="$BUILD_WORKSPACE/docker-work"
rm -rf "$stage_root"
rm -rf "$docker_work"
mkdir -p "$payload_root" "$payload_artifacts" "$docker_work"
chmod 0777 "$docker_work"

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

docker build --platform linux/arm64 \
  "${brainafk_source_build_args[@]}" \
  -t "$UMDK_FULL_PAYLOAD_BUILDER_IMAGE_TAG" \
  -f "$builder_dockerfile" "$(dirname "$builder_dockerfile")" >/dev/null

docker run --rm --platform linux/arm64 \
  --user "$(id -u):$(id -g)" \
  -e "UMDK_REPO_PATH=/umdk-src" \
  -e "PAYLOAD_ROOT=/payload/rootfs" \
  -e "PAYLOAD_ARTIFACTS=/payload/artifacts" \
  -e "BUILD_WORKSPACE=/work" \
  -e "BUILD_JOBS=${BUILD_JOBS:-$(nproc)}" \
  -e "UMDK_FULL_PAYLOAD_REQUIRE_CAM=$UMDK_FULL_PAYLOAD_REQUIRE_CAM" \
  -v "$UMDK_REPO_PATH:/umdk-src:ro" \
  -v "$stage_root:/payload" \
  -v "$docker_work:/work" \
  -v "$script_dir:/scripts:ro" \
  "$UMDK_FULL_PAYLOAD_BUILDER_IMAGE_TAG" \
  bash /scripts/docker-build-umdk-full-payload.sh

find "$payload_root/usr/bin" "$payload_root/usr/sbin" "$payload_root/usr/lib" \
  "$payload_root/usr/lib64" -type f \( -perm -0100 -o -name '*.so*' \) \
  -printf '%P\n' 2>/dev/null | sort \
  > "$payload_artifacts/umdk-full-payload-list.txt"

package="$UMDK_FULL_PAYLOAD_OUTPUT_DIR/umdk-full-src-payload.tar.gz"
tar -C "$stage_root" -czf "$package" rootfs artifacts
printf '%s\n' "$package"
