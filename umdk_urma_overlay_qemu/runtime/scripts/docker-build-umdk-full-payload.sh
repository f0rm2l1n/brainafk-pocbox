#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Zhongjing Security Team
# SPDX-License-Identifier: LicenseRef-Zhongjing-PocBox-Customer-Collaboration-1.0
set -euo pipefail

: "${UMDK_REPO_PATH:?}"
: "${PAYLOAD_ROOT:?}"
: "${PAYLOAD_ARTIFACTS:?}"
: "${BUILD_WORKSPACE:?}"
: "${BUILD_JOBS:=2}"
: "${UMDK_FULL_PAYLOAD_REQUIRE_CAM:=0}"

require_dir() {
  local path="$1"
  local label="$2"
  if [[ ! -d "$path" ]]; then
    echo "missing $label: $path" >&2
    exit 1
  fi
}

require_path_in_payload() {
  local path="$1"
  local label="$2"
  if [[ ! -e "$PAYLOAD_ROOT/$path" ]]; then
    echo "UMDK full payload missing $label: $path" >&2
    exit 1
  fi
}

component_list() {
  local component="$1"
  shift
  local roots=()
  local root
  for root in "$@"; do
    [[ -e "$root" ]] && roots+=("$root")
  done
  if [[ "${#roots[@]}" -eq 0 ]]; then
    : > "$PAYLOAD_ARTIFACTS/umdk-${component}-payload-list.txt"
    return 0
  fi
  find "${roots[@]}" -type f \
    \( -perm -0100 -o -name '*.so*' -o -name '*.h' -o -name '*.conf' -o -name '*.service' \) \
    -printf '%P\n' | sort > "$PAYLOAD_ARTIFACTS/umdk-${component}-payload-list.txt"
}

assert_aarch64_elfs() {
  local root="$1"
  local label="$2"
  local bad=""
  while IFS= read -r -d '' elf; do
    if readelf -h "$elf" >/dev/null 2>&1 \
      && ! readelf -h "$elf" | grep -q 'Machine:.*AArch64'; then
      bad="$elf"
      break
    fi
  done < <(find "$root" -type f -print0)
  if [[ -n "$bad" ]]; then
    echo "$label produced a non-AArch64 ELF: $bad" >&2
    exit 1
  fi
}

copy_install_tree() {
  local install_root="$1"
  if [[ -d "$install_root" ]]; then
    cp -a "$install_root/." "$PAYLOAD_ROOT/"
  fi
}

require_dir "$UMDK_REPO_PATH/src/cam" "UMDK src/cam"
require_dir "$UMDK_REPO_PATH/src/ulock" "UMDK src/ulock"
require_dir "$UMDK_REPO_PATH/src/urma" "UMDK src/urma"
require_dir "$UMDK_REPO_PATH/src/urma/third_party/libummu" "UMDK libummu source"
require_dir "$UMDK_REPO_PATH/src/urpc" "UMDK src/urpc"
require_dir "$UMDK_REPO_PATH/src/usock" "UMDK src/usock"
mkdir -p "$BUILD_WORKSPACE" "$PAYLOAD_ROOT" "$PAYLOAD_ARTIFACTS"

pkgconfig_dir="$BUILD_WORKSPACE/pkgconfig"
mkdir -p "$pkgconfig_dir"
if ! pkg-config --exists libkeyutils; then
  cat > "$pkgconfig_dir/libkeyutils.pc" <<'EOF'
prefix=/usr
exec_prefix=${prefix}
libdir=${exec_prefix}/lib
includedir=${prefix}/include

Name: libkeyutils
Description: Linux key management library
Version: 1.0
Libs: -lkeyutils
Cflags:
EOF
fi
export PKG_CONFIG_PATH="$pkgconfig_dir:${PKG_CONFIG_PATH:-}"

ummu_build="$BUILD_WORKSPACE/libummu"
ummu_install="$BUILD_WORKSPACE/libummu-install"
rm -rf "$ummu_build" "$ummu_install"
cmake -S "$UMDK_REPO_PATH/src/urma/third_party/libummu" -B "$ummu_build" \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DPROJECT_VERSION=0.0.3 \
  -DLIB_SOVERSION=0
cmake --build "$ummu_build" -j "$BUILD_JOBS"
DESTDIR="$ummu_install" cmake --install "$ummu_build"
assert_aarch64_elfs "$ummu_install" "libummu CMake build"
copy_install_tree "$ummu_install"

export CPATH="$PAYLOAD_ROOT/usr/include:${CPATH:-}"
export LIBRARY_PATH="$PAYLOAD_ROOT/usr/lib64:$PAYLOAD_ROOT/usr/lib:${LIBRARY_PATH:-}"
export LD_LIBRARY_PATH="$PAYLOAD_ROOT/usr/lib64:$PAYLOAD_ROOT/usr/lib:${LD_LIBRARY_PATH:-}"

base_build="$BUILD_WORKSPACE/core"
base_install="$BUILD_WORKSPACE/core-install"
rm -rf "$base_build" "$base_install"
cmake -S "$UMDK_REPO_PATH/src" -B "$base_build" \
  -DBUILD_ALL=disable \
  -DBUILD_URMA=enable \
  -DBUILD_DLOCK=enable \
  -DBUILD_URPC=enable \
  -DBUILD_UMS=disable \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_LIBDIR=lib64 \
  -DCMAKE_PREFIX_PATH="$PAYLOAD_ROOT/usr;$PAYLOAD_ROOT/usr/lib64;$PAYLOAD_ROOT/usr/lib" \
  -DCMAKE_LIBRARY_PATH="$PAYLOAD_ROOT/usr/lib64;$PAYLOAD_ROOT/usr/lib" \
  -DCMAKE_INCLUDE_PATH="$PAYLOAD_ROOT/usr/include"
cmake --build "$base_build" -j "$BUILD_JOBS"
DESTDIR="$base_install" cmake --install "$base_build"
assert_aarch64_elfs "$base_install" "UMDK core CMake build"
copy_install_tree "$base_install"

ums_tools_build="$BUILD_WORKSPACE/ums-tools"
ums_tools_install="$BUILD_WORKSPACE/ums-tools-install"
rm -rf "$ums_tools_build" "$ums_tools_install"
cmake -S "$UMDK_REPO_PATH/src/usock/ums/tools" -B "$ums_tools_build" \
  -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$ums_tools_build" -j "$BUILD_JOBS"
DESTDIR="$ums_tools_install" cmake --install "$ums_tools_build"
assert_aarch64_elfs "$ums_tools_install" "UMS tools build"
copy_install_tree "$ums_tools_install"

ums_agent_build="$BUILD_WORKSPACE/ums-agent"
ums_agent_install="$BUILD_WORKSPACE/ums-agent-install"
rm -rf "$ums_agent_build" "$ums_agent_install"
cmake -S "$UMDK_REPO_PATH/src/usock/ums/ums_agent" -B "$ums_agent_build" \
  -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$ums_agent_build" -j "$BUILD_JOBS"
DESTDIR="$ums_agent_install" cmake --install "$ums_agent_build"
assert_aarch64_elfs "$ums_agent_install" "UMS agent build"
copy_install_tree "$ums_agent_install"

cam_status="built"
cam_build="$BUILD_WORKSPACE/cam-ascend-kernels"
cam_install="$BUILD_WORKSPACE/cam-ascend-kernels-install"
rm -rf "$cam_build" "$cam_install"
if cmake -S "$UMDK_REPO_PATH/src/cam/comm_operator/ascend_kernels" -B "$cam_build" \
    -DCMAKE_INSTALL_PREFIX=/usr >"$PAYLOAD_ARTIFACTS/cam-configure.log" 2>&1; then
  cmake --build "$cam_build" -j "$BUILD_JOBS" >"$PAYLOAD_ARTIFACTS/cam-build.log" 2>&1
  DESTDIR="$cam_install" cmake --install "$cam_build" >"$PAYLOAD_ARTIFACTS/cam-install.log" 2>&1
  assert_aarch64_elfs "$cam_install" "CAM ascend kernels build"
  copy_install_tree "$cam_install"
else
  cam_status="missing_ascend_build_environment"
  if [[ "$UMDK_FULL_PAYLOAD_REQUIRE_CAM" == "1" ]]; then
    echo "CAM build failed; see $PAYLOAD_ARTIFACTS/cam-configure.log" >&2
    exit 1
  fi
fi

require_path_in_payload "usr/bin/urma_admin" "URMA admin"
require_path_in_payload "usr/lib64/liburma.so" "URMA library"
require_path_in_payload "usr/lib64/libummu.so" "UMMU library"
require_path_in_payload "usr/lib64/libdlockm.so" "DLock common library"
require_path_in_payload "usr/lib64/libdlockc.so" "DLock client library"
require_path_in_payload "usr/lib64/libdlocks.so" "DLock server library"
require_path_in_payload "usr/bin/dlock_primary_test" "DLock primary example"
require_path_in_payload "usr/bin/dlock_client_test" "DLock client example"
require_path_in_payload "usr/lib64/liburpc_framework.so" "URPC framework library"
require_path_in_payload "usr/bin/urpc_admin" "URPC admin"
require_path_in_payload "usr/bin/ums_run" "UMS run helper"
require_path_in_payload "usr/sbin/ums_agent" "UMS agent"

component_list "urma" "$PAYLOAD_ROOT/usr/bin" "$PAYLOAD_ROOT/usr/lib64" "$PAYLOAD_ROOT/usr/include"
grep -E '(^|/)urma|liburma|tpsa' "$PAYLOAD_ARTIFACTS/umdk-urma-payload-list.txt" \
  > "$PAYLOAD_ARTIFACTS/umdk-urma-payload-list.txt.tmp" || true
mv "$PAYLOAD_ARTIFACTS/umdk-urma-payload-list.txt.tmp" "$PAYLOAD_ARTIFACTS/umdk-urma-payload-list.txt"

component_list "ulock" "$PAYLOAD_ROOT/usr/bin" "$PAYLOAD_ROOT/usr/lib64" "$PAYLOAD_ROOT/usr/include"
grep -Ei 'dlock|ulock' "$PAYLOAD_ARTIFACTS/umdk-ulock-payload-list.txt" \
  > "$PAYLOAD_ARTIFACTS/umdk-ulock-payload-list.txt.tmp" || true
mv "$PAYLOAD_ARTIFACTS/umdk-ulock-payload-list.txt.tmp" "$PAYLOAD_ARTIFACTS/umdk-ulock-payload-list.txt"

component_list "urpc" "$PAYLOAD_ROOT/usr/bin" "$PAYLOAD_ROOT/usr/lib64" "$PAYLOAD_ROOT/usr/include" "$PAYLOAD_ROOT/etc"
grep -Ei 'urpc|umq' "$PAYLOAD_ARTIFACTS/umdk-urpc-payload-list.txt" \
  > "$PAYLOAD_ARTIFACTS/umdk-urpc-payload-list.txt.tmp" || true
mv "$PAYLOAD_ARTIFACTS/umdk-urpc-payload-list.txt.tmp" "$PAYLOAD_ARTIFACTS/umdk-urpc-payload-list.txt"

component_list "usock" "$PAYLOAD_ROOT/usr/bin" "$PAYLOAD_ROOT/usr/sbin" "$PAYLOAD_ROOT/usr/lib" "$PAYLOAD_ROOT/etc"
grep -Ei 'ums' "$PAYLOAD_ARTIFACTS/umdk-usock-payload-list.txt" \
  > "$PAYLOAD_ARTIFACTS/umdk-usock-payload-list.txt.tmp" || true
mv "$PAYLOAD_ARTIFACTS/umdk-usock-payload-list.txt.tmp" "$PAYLOAD_ARTIFACTS/umdk-usock-payload-list.txt"

find "$PAYLOAD_ROOT" -type f -printf '%P\n' | grep -Ei 'cam|ascend|comm_operator|npu' | sort \
  > "$PAYLOAD_ARTIFACTS/umdk-cam-payload-list.txt" || true
if [[ "$UMDK_FULL_PAYLOAD_REQUIRE_CAM" == "1" && ! -s "$PAYLOAD_ARTIFACTS/umdk-cam-payload-list.txt" ]]; then
  echo "CAM build produced no payload files" >&2
  exit 1
fi

cat > "$PAYLOAD_ARTIFACTS/umdk-full-payload-manifest.env" <<EOF
UMDK_SOURCE=$UMDK_REPO_PATH
CAM_STATUS=$cam_status
BUILD_ARCH=$(uname -m)
EOF
