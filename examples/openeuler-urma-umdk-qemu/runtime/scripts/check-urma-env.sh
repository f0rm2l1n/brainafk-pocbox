#!/bin/sh
set -eu

export LD_LIBRARY_PATH=/usr/lib64:/usr/lib64/urma:/usr/lib:/lib

runtime_root="$(cd "$(dirname "$0")/.." && pwd)"
if [ "$runtime_root" = "//" ]; then
  runtime_root="/"
fi
artifacts_dir="$runtime_root/artifacts"
logs_dir="$runtime_root/logs"
mkdir -p "$artifacts_dir" "$logs_dir"

health_json="$artifacts_dir/health.json"
dmesg_log="$logs_dir/dmesg-after-init.txt"
execution_context="host_bundle"
guest_device_checks_live=false

if [ "$runtime_root" = "/" ]; then
  execution_context="guest_runtime"
  guest_device_checks_live=true
fi

launcher=""
for candidate in "$runtime_root/start-qemu.sh" "$runtime_root/run-qemu.sh" "$runtime_root/boot.sh"; do
  if [ -x "$candidate" ] || [ -f "$candidate" ]; then
    launcher="$candidate"
    break
  fi
done

module_dir="$runtime_root/modules"
if [ "$runtime_root" = "/" ]; then
  module_dir="/lib/modules"
fi

module_count=0
if [ -d "$module_dir" ]; then
  module_count="$(find "$module_dir" -maxdepth 1 -type f -name '*.ko' | wc -l | tr -d ' ')"
fi

usr_dir="$runtime_root/usr"
if [ "$runtime_root" = "/" ]; then
  usr_dir="/usr"
fi

module_loaded() {
  module="$1"
  if [ "$guest_device_checks_live" = true ] && command -v lsmod >/dev/null 2>&1; then
    lsmod 2>/dev/null | awk '{print $1}' | grep -qx "$module"
    return $?
  fi
  return 1
}

command_status() {
  cmd="$1"
  shift
  if [ "$guest_device_checks_live" = true ] && command -v "$cmd" >/dev/null 2>&1; then
    set +e
    "$cmd" "$@" >/dev/null 2>&1
    status="$?"
    set -e
    printf '%s\n' "$status"
    return 0
  fi
  printf '%s\n' "not_run"
}

if [ "$guest_device_checks_live" = true ] && command -v dmesg >/dev/null 2>&1; then
  dmesg >"$dmesg_log" 2>/dev/null || true
else
  : >"$dmesg_log"
fi

ubagg_present=false
uburma_present=false
if [ -e /dev/ubagg ]; then
  ubagg_present=true
fi
set -- /dev/uburma/*
if [ -e "$1" ]; then
  uburma_present=true
fi

sim_status_path="/sys/kernel/debug/brainafk_urma_sim/status"
sim_status=""
if [ -f "$sim_status_path" ]; then
  sim_status="$(tr '\n' ';' <"$sim_status_path" | sed 's/;$//')"
fi

cat >"$health_json" <<JSON
{
  "runtime_root": "$runtime_root",
  "execution_context": "$execution_context",
  "guest_device_checks_live": $guest_device_checks_live,
  "launcher": "$launcher",
  "rootfs_present": $( if [ -f "$runtime_root/rootfs.cpio" ] || [ -f "$runtime_root/initramfs.cpio" ]; then echo true; else echo false; fi ),
  "module_load_order_present": $( if [ -f "$runtime_root/scripts/module-load-order.txt" ] || [ -f "$runtime_root/artifacts/module-load-order.txt" ]; then echo true; else echo false; fi ),
  "module_count": $module_count,
  "ubagg_present": $ubagg_present,
  "uburma_present": $uburma_present,
  "uburma_simdev_present": $( if [ -e /dev/uburma/brainafk_urma0 ]; then echo true; else echo false; fi ),
  "simulator_ko_present": $( if [ -f "$module_dir/urma_sim.ko" ]; then echo true; else echo false; fi ),
  "ums_ko_present": $( if [ -f "$module_dir/ums.ko" ]; then echo true; else echo false; fi ),
  "ums_loaded": $( if module_loaded ums; then echo true; else echo false; fi ),
  "ums_proc_net_present": $( if [ -e /proc/net/ums ] || [ -e /proc/net/ums6 ]; then echo true; else echo false; fi ),
  "ums_sysctl_present": $( if [ -d /proc/sys/net/ums ]; then echo true; else echo false; fi ),
  "ums_qemu_acceleration_supported": false,
  "umdk_user_payload_present": $( if [ -x "$usr_dir/bin/urma_admin" ] && [ -e "$usr_dir/lib64/liburma.so" ]; then echo true; else echo false; fi ),
  "urma_admin_present": $( if [ -x "$usr_dir/bin/urma_admin" ]; then echo true; else echo false; fi ),
  "liburma_present": $( if [ -e "$usr_dir/lib64/liburma.so" ]; then echo true; else echo false; fi ),
  "liburma_udma_provider_present": $( if [ -e "$usr_dir/lib64/urma/liburma-udma.so" ]; then echo true; else echo false; fi ),
  "urma_admin_help_status": "$(command_status urma_admin --help)",
  "simulator_status_path": "$sim_status_path",
  "simulator_status": "$sim_status",
  "dmesg_log": "$dmesg_log"
}
JSON

cat "$health_json"
