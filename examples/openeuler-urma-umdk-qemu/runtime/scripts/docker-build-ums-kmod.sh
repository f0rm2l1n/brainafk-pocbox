#!/usr/bin/env bash
set -euo pipefail

: "${UMDK_REPO_PATH:?}"
: "${URMA_KMOD_SDK_PATH:?}"
: "${OUTPUT_ROOT:?}"
: "${BUILD_WORKSPACE:?}"
: "${EXPECTED_ABI_ID:=}"

manifest="$URMA_KMOD_SDK_PATH/abi-manifest.env"
if [[ ! -f "$manifest" ]]; then
  echo "missing SDK ABI manifest: $manifest" >&2
  exit 1
fi
actual_abi="$(sed -n 's/^ABI_ID=//p' "$manifest" | head -n 1)"
if [[ -n "$EXPECTED_ABI_ID" && "$actual_abi" != "$EXPECTED_ABI_ID" ]]; then
  echo "SDK ABI mismatch: expected $EXPECTED_ABI_ID, got $actual_abi" >&2
  exit 1
fi

ums_source="$UMDK_REPO_PATH/src/usock/ums/kmod/ums"
ums_build="$BUILD_WORKSPACE/ums-kmod"
rm -rf "$ums_build"
mkdir -p "$ums_build" "$OUTPUT_ROOT/modules" "$OUTPUT_ROOT/artifacts"
rsync -a --delete "$ums_source/" "$ums_build/"
sed -i 's#-I/home/wh/Projects/umdk/src/usock/ums/kmod/ums#-I$(src)#g' "$ums_build/Kbuild"
if grep -q '/home/wh/Projects/umdk' "$ums_build/Kbuild"; then
  echo "UMS Kbuild still contains a developer-local include path" >&2
  exit 1
fi

make -C "$URMA_KMOD_SDK_PATH/kernel-source" O="$URMA_KMOD_SDK_PATH/kernel-build" \
  M="$ums_build" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- modules

if [[ ! -f "$ums_build/ums.ko" ]]; then
  echo "UMS build did not produce ums.ko" >&2
  exit 1
fi
if ! readelf -h "$ums_build/ums.ko" 2>/dev/null | grep -q 'Machine:.*AArch64'; then
  echo "built ums.ko is not AArch64" >&2
  exit 1
fi

cp "$ums_build/ums.ko" "$OUTPUT_ROOT/modules/ums.ko"
{
  printf 'abi_id=%s\n' "$actual_abi"
  printf 'umdk_source=%s\n' "$UMDK_REPO_PATH"
  if command -v modinfo >/dev/null 2>&1; then
    modinfo "$ums_build/ums.ko" 2>/dev/null | sed 's/^/modinfo./' || true
  fi
} > "$OUTPUT_ROOT/artifacts/ums-kmod-build.env"
