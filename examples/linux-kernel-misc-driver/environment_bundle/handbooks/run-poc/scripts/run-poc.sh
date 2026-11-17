#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-$(cd "$script_dir/../../.." && pwd)}"
source "$bundle_root/lib/ssh-common.sh"
env_load_ssh_slot

artifact_root="$(env_cfg ARTIFACT_ROOT)"
mkdir -p "$artifact_root"
set +e
ssh_exec env QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-600}" \
  pocenv-run --slot "$slot_id" > "$artifact_root/run.stdout.log" 2>&1
run_exit=$?
set -e
ssh_copy_from "$(jq -r '.logs.serial_log' "$slot_json")" \
  "$artifact_root/qemu-serial.log"
printf 'run_exit=%s\n' "$run_exit" > "$artifact_root/run-status.txt"
grep -q 'module inserted' "$artifact_root/qemu-serial.log"
grep -q 'guest ready' "$artifact_root/qemu-serial.log"
echo "run_exit=$run_exit"
