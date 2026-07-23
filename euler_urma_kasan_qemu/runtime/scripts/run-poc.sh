#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <poc-command> [args...]" >&2
  exit 64
fi

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$runtime_root/artifacts" "$runtime_root/logs"

shell_quote() {
  local value="$1"
  value="${value//\'/\'\\\'\'}"
  printf "'%s'" "$value"
}

run_dir="$(mktemp -d "$runtime_root/artifacts/poc-run-XXXXXX")"

poc_init="$run_dir/poc-init.sh"
custom_initramfs="$run_dir/rootfs-poc.cpio"
pre_poc_health_log="$run_dir/pre-poc-health.log"
serial_log="$run_dir/poc-qemu.log"
timeout_seconds="${BRAINAFK_QEMU_TIMEOUT_SECONDS:-180}"
status_marker="BRAINAFK_POC_EXIT_STATUS="

"$runtime_root/scripts/check-urma-env.sh" >"$pre_poc_health_log" || true

{
  printf '%s\n' '#!/bin/sh'
  printf '%s\n' 'set -u'
  printf '%s\n' 'set +e'
  for arg in "$@"; do
    printf '%s ' "$(shell_quote "$arg")"
  done
  printf '\n'
  printf '%s\n' 'status=$?'
  printf '%s\n' "echo ${status_marker}\${status}"
  printf '%s\n' 'exit "$status"'
} >"$poc_init"
chmod +x "$poc_init"

"$runtime_root/scripts/build-poc-initramfs.sh" "$poc_init" "$custom_initramfs" batch

if [[ ! -x "$runtime_root/start-qemu.sh" ]]; then
  echo "missing qemu launcher: $runtime_root/start-qemu.sh" >&2
  exit 66
fi
if ! command -v timeout >/dev/null 2>&1; then
  echo "timeout command is required for run-poc.sh" >&2
  exit 69
fi

set +e
BRAINAFK_INITRD_PATH="$custom_initramfs" \
  timeout --foreground --kill-after=5 "${timeout_seconds}" \
  "$runtime_root/start-qemu.sh" 2>&1 | tee "$serial_log"
runner_status=${PIPESTATUS[0]}
set -e

if [[ "$runner_status" -eq 124 ]]; then
  echo "QEMU PoC run timed out after ${timeout_seconds}s" >&2
  exit 124
fi
if [[ "$runner_status" -ne 0 ]]; then
  echo "run-poc wrapper exited with status ${runner_status}" >&2
fi

guest_status="$(
  grep -Eo "${status_marker}[0-9]+" "$serial_log" 2>/dev/null | tail -n 1 | cut -d= -f2
)"
if [[ -z "$guest_status" ]]; then
  echo "guest exit marker not found in $serial_log" >&2
  exit "${runner_status:-1}"
fi

exit "$guest_status"
