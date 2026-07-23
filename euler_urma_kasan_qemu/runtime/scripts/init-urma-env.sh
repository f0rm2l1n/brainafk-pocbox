#!/bin/sh
set -eu

export LD_LIBRARY_PATH=/usr/lib64:/usr/lib64/urma:/usr/lib:/lib

runtime_root="$(cd "$(dirname "$0")/.." && pwd)"
if [ "$runtime_root" = "//" ]; then
  runtime_root="/"
fi
logs_dir="$runtime_root/logs"
mkdir -p "$logs_dir"
log="$logs_dir/boot-init.log"
: >"$log"

log_msg() {
  printf '%s\n' "$*" | tee -a "$log" >&2
}

ensure_mount() {
  type="$1"
  target="$2"
  if [ -d "$target" ] && ! grep -qs " $target " /proc/mounts; then
    mount -t "$type" "$type" "$target" >>"$log" 2>&1 || true
  fi
}

module_order_file() {
  for candidate in \
    "$runtime_root/scripts/module-load-order.txt" \
    "$runtime_root/artifacts/module-load-order.txt"; do
    if [ -f "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

load_module() {
  name="$1"
  path="$runtime_root/modules/$name.ko"
  if lsmod 2>/dev/null | awk '{print $1}' | grep -qx "$name"; then
    log_msg "module already loaded: $name"
    return 0
  fi
  if [ ! -f "$path" ]; then
    log_msg "module missing: $path"
    return 1
  fi
  log_msg "loading module: $path"
  insmod "$path" >>"$log" 2>&1
}

ensure_mount proc /proc
ensure_mount sysfs /sys
ensure_mount devtmpfs /dev
ensure_mount debugfs /sys/kernel/debug

order_file="$(module_order_file || true)"
if [ -n "$order_file" ]; then
  while IFS= read -r module || [ -n "$module" ]; do
    module="${module%.ko}"
    [ -n "$module" ] || continue
    load_module "$module" || true
  done <"$order_file"
else
  log_msg "module order file missing under scripts/ or artifacts/"
fi

"$runtime_root/scripts/check-urma-env.sh" | tee -a "$log"
