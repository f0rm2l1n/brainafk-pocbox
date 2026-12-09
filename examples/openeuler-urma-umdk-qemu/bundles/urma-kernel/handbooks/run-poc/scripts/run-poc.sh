#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and (.[0].slot_id // "") != ""' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

slot_id="$(jq -r '.slot_id // empty' "$slot_json")"
work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
shared_dir="$(jq -r '.shared_dir // empty' "$slot_json")"
[ -n "$slot_id" ] && [ -n "$work_dir" ] && [ -n "$shared_dir" ] || {
  echo "slot json missing slot_id, work_dir, or shared_dir" >&2
  exit 2
}

mkdir -p "$work_dir/run"
serial_log="$work_dir/run/qemu-serial.log"
lock_file="$work_dir/run/qemu.lock"
pid_file="$work_dir/run/qemu.pid"
exec 9>"$lock_file"
flock -n 9 || { echo "slot already running: $slot_id" >&2; exit 3; }

stage_rt="$work_dir/run/stage-rt"
rm -rf "$stage_rt"
mkdir -p "$stage_rt/modules" "$stage_rt/scripts"
ln -sfn "$work_dir/runtime/rootfs.cpio" "$stage_rt/rootfs.cpio"
cp -a "$work_dir/modules/." "$stage_rt/modules/"
if compgen -G "$work_dir/mod_in/*.ko" >/dev/null; then
  cp -f "$work_dir/mod_in/"*.ko "$stage_rt/modules/"
fi
cp "$shared_dir/scripts/build-poc-initramfs.sh" "$stage_rt/scripts/build-poc-initramfs.sh"
cp "$shared_dir/scripts/check-urma-env.sh" "$stage_rt/scripts/check-urma-env.sh"

poc_init="$work_dir/run/poc-init.sh"
if [ "$#" -gt 0 ]; then
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' 'set +e'
    printf '%s\n' "$*"
    printf '%s\n' 'status=$?'
    printf '%s\n' 'echo "BRAINAFK_POC_EXIT_STATUS=${status}"'
    printf '%s\n' 'exit "$status"'
  } > "$poc_init"
elif [ -s "$work_dir/poc_in/poc" ]; then
  cat > "$poc_init" <<'EOF'
#!/bin/sh
set +e
/poc
status=$?
echo "BRAINAFK_POC_EXIT_STATUS=${status}"
exit "$status"
EOF
else
  cat > "$poc_init" <<'EOF'
#!/bin/sh
set +e
ls -la /dev/uburma/ 2>/dev/null || true
echo "BRAINAFK_POC_EXIT_STATUS=0"
exit 0
EOF
fi
chmod +x "$poc_init"

poc_cpio="$work_dir/run/rootfs-poc.cpio"
"$stage_rt/scripts/build-poc-initramfs.sh" "$poc_init" "$poc_cpio" batch >/dev/null

if [ -s "$work_dir/poc_in/poc" ]; then
  poc_overlay_dir="$work_dir/run/poc-overlay"
  rm -rf "$poc_overlay_dir"
  mkdir -p "$poc_overlay_dir"
  cp "$work_dir/poc_in/poc" "$poc_overlay_dir/poc"
  chmod 0755 "$poc_overlay_dir/poc"
  (cd "$poc_overlay_dir" && find . -print0 | cpio --null -o --format=newc 2>/dev/null) >> "$poc_cpio"
fi

cpu_arg="${QEMU_CPU:-cortex-a57}"
if [ -e /dev/kvm ] && { [ "$(uname -m)" = "aarch64" ] || [ "$(uname -m)" = "arm64" ]; }; then
  kvm_args=(-enable-kvm)
else
  kvm_args=()
fi

: > "$serial_log"
set +e
timeout --foreground --kill-after=5 "${QEMU_TIMEOUT_SECONDS:-180}" \
  qemu-system-aarch64 "${kvm_args[@]}" \
    -name "pocenv-$slot_id" -pidfile "$pid_file" \
    -machine virt -cpu "$cpu_arg" -smp "${QEMU_SMP:-4}" -m "${QEMU_MEMORY_MB:-2048}" \
    -nodefaults \
    -kernel "$work_dir/runtime/Image" \
    -initrd "$poc_cpio" \
    -append "${POCENV_KERNEL_APPEND:-console=ttyAMA0 quiet nokaslr panic=1 selinux=0}" \
    -nographic -serial stdio -monitor none -no-reboot \
  > "$serial_log" 2>&1
rc=$?
set -e

rm -f "$pid_file"
printf '%s\n' "$rc" > "$work_dir/run/run.exit"
if [ -n "${BRAINAFK_ARTIFACT_ROOT:-}" ]; then
  mkdir -p "$BRAINAFK_ARTIFACT_ROOT"
  cp "$serial_log" "$BRAINAFK_ARTIFACT_ROOT/qemu-serial.log"
fi

echo "run_exit=$rc"
echo "serial_log=$serial_log"
