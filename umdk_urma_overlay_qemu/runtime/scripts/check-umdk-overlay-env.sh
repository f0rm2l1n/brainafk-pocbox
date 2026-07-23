#!/usr/bin/env bash
set -euo pipefail

: "${OUTPUT_ROOT:=}"

if [[ -n "$OUTPUT_ROOT" ]]; then
  if [[ ! -x "$OUTPUT_ROOT/scripts/check-urma-env.sh" && ! -f "$OUTPUT_ROOT/scripts/check-urma-env.sh" ]]; then
    echo "missing overlay healthcheck: $OUTPUT_ROOT/scripts/check-urma-env.sh" >&2
    exit 1
  fi
  if [[ ! -f "$OUTPUT_ROOT/rootfs.cpio" ]]; then
    echo "missing overlay rootfs: $OUTPUT_ROOT/rootfs.cpio" >&2
    exit 1
  fi

  mkdir -p "$OUTPUT_ROOT/artifacts"
  base_health="$("$OUTPUT_ROOT/scripts/check-urma-env.sh")"
  rootfs_list="$OUTPUT_ROOT/artifacts/rootfs-file-list.txt"
  cpio -it --quiet < "$OUTPUT_ROOT/rootfs.cpio" > "$rootfs_list"

  has_rootfs_path() {
    local path="$1"
    grep -qx "$path" "$rootfs_list" || grep -qx "./$path" "$rootfs_list"
  }

  bool_for_path() {
    if has_rootfs_path "$1"; then
      echo true
    else
      echo false
    fi
  }

  nonempty_artifact() {
    if [[ -s "$OUTPUT_ROOT/artifacts/$1" ]]; then
      echo true
    else
      echo false
    fi
  }

  rootfs_ums_ko_present="$(bool_for_path "lib/modules/ums.ko")"
  rootfs_urma_admin_present="$(bool_for_path "usr/bin/urma_admin")"
  rootfs_liburma_present="$(bool_for_path "usr/lib64/liburma.so")"
  rootfs_libummu_present="$(bool_for_path "usr/lib64/libummu.so")"
  rootfs_liburma_udma_provider_present="$(bool_for_path "usr/lib64/urma/liburma-udma.so")"
  rootfs_dlock_payload_present=false
  if has_rootfs_path "usr/lib64/libdlockm.so" \
      && has_rootfs_path "usr/lib64/libdlockc.so" \
      && has_rootfs_path "usr/lib64/libdlocks.so" \
      && has_rootfs_path "usr/bin/dlock_primary_test" \
      && has_rootfs_path "usr/bin/dlock_client_test"; then
    rootfs_dlock_payload_present=true
  fi
  rootfs_urpc_payload_present=false
  if has_rootfs_path "usr/lib64/liburpc_framework.so" && has_rootfs_path "usr/bin/urpc_admin"; then
    rootfs_urpc_payload_present=true
  fi
  rootfs_ums_userspace_payload_present=false
  if has_rootfs_path "usr/bin/ums_run" && has_rootfs_path "usr/sbin/ums_agent"; then
    rootfs_ums_userspace_payload_present=true
  fi
  rootfs_cam_payload_present="$(nonempty_artifact "umdk-cam-payload-list.txt")"
  cam_status="$(
    sed -n 's/^CAM_STATUS=//p' "$OUTPUT_ROOT/artifacts/overlay-manifest.env" \
      2>/dev/null | head -n 1
  )"
  cam_status="${cam_status:-unknown}"
  cam_asc_supported=false
  if [[ "$cam_status" == "built" ]]; then
    cam_asc_supported=true
  fi
  rootfs_umdk_user_payload_present=false
  if [[ "$rootfs_urma_admin_present" == "true" \
      && "$rootfs_liburma_present" == "true" \
      && "$rootfs_libummu_present" == "true" \
      && "$rootfs_dlock_payload_present" == "true" \
      && "$rootfs_urpc_payload_present" == "true" \
      && "$rootfs_ums_userspace_payload_present" == "true" ]]; then
    rootfs_umdk_user_payload_present=true
  fi

  cat > "$OUTPUT_ROOT/artifacts/overlay-host-health.json" <<JSON
{
  "runtime_root": "$OUTPUT_ROOT",
  "execution_context": "host_overlay_bundle",
  "base_health": $base_health,
  "rootfs_ums_ko_present": $rootfs_ums_ko_present,
  "rootfs_umdk_user_payload_present": $rootfs_umdk_user_payload_present,
  "rootfs_urma_admin_present": $rootfs_urma_admin_present,
  "rootfs_liburma_present": $rootfs_liburma_present,
  "rootfs_libummu_present": $rootfs_libummu_present,
  "rootfs_liburma_udma_provider_present": $rootfs_liburma_udma_provider_present,
  "rootfs_dlock_payload_present": $rootfs_dlock_payload_present,
  "rootfs_urpc_payload_present": $rootfs_urpc_payload_present,
  "rootfs_ums_userspace_payload_present": $rootfs_ums_userspace_payload_present,
  "rootfs_cam_payload_present": $rootfs_cam_payload_present,
  "cam_status": "$cam_status",
  "cam_asc_supported": $cam_asc_supported
}
JSON
  cat "$OUTPUT_ROOT/artifacts/overlay-host-health.json"
  if [[ "$rootfs_ums_ko_present" != "true" \
      || "$rootfs_umdk_user_payload_present" != "true" \
      || "$rootfs_liburma_udma_provider_present" != "true" ]]; then
    echo "UMDK overlay rootfs missing required kernel module or source-built payload" >&2
    exit 1
  fi
  exit 0
fi

if [[ -x /scripts/check-urma-env.sh || -f /scripts/check-urma-env.sh ]]; then
  exec /scripts/check-urma-env.sh
fi

echo "set OUTPUT_ROOT on the host or run inside the guest runtime" >&2
exit 1
