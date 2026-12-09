#!/usr/bin/env bash
pocenv_load_slot() {
  slot_id="${1:-}"
  [[ "$slot_id" =~ ^qemu-kasan-slot-[1-9][0-9]*$ ]] || { echo "invalid slot id: $slot_id" >&2; return 2; }
  shared_dir=/srv/pocenv/shared
  slot_dir="/srv/pocenv/slots/$slot_id"
  slots_dir=/srv/pocenv/slots
  kernel_image="$slot_dir/runtime/Image"
  rootfs_template="$shared_dir/runtime/rootfs.cpio"
  rootfs_cpio="$slot_dir/runtime/rootfs.cpio"
  module_ko="$slot_dir/payloads/vuln_misc.ko"
  run_dir="$slot_dir/run"
  health_dir="$slot_dir/healthcheck"
  evidence_dir="$slot_dir/evidence"
  poc_in_dir="$slot_dir/poc_in"
  mod_in_dir="$slot_dir/mod_in"
  mod_src_dir="$slot_dir/mod_src"
  serial_log="$run_dir/qemu-serial.log"
  pid_file="$run_dir/qemu.pid"
  lock_file="$run_dir/qemu.lock"
}
pocenv_require_slot_files() {
  test -s "$kernel_image" || { echo "missing kernel: $kernel_image" >&2; return 2; }
  test -s "$rootfs_template" || { echo "missing rootfs template: $rootfs_template" >&2; return 2; }
  test -s "$rootfs_cpio" || { echo "missing working rootfs: $rootfs_cpio" >&2; return 2; }
  case "$rootfs_cpio" in "$slot_dir"/*) ;; *) echo "working rootfs escaped slot" >&2; return 2 ;; esac
  test -s "$module_ko" || { echo "missing slot module: $module_ko" >&2; return 2; }
  (cd "$slot_dir" && sha256sum --check --strict "$shared_dir/recovery-assets.sha256")
}
