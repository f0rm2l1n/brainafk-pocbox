#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-$(cd "$script_dir/../../.." && pwd)}"
source "$bundle_root/lib/ssh-common.sh"
env_load_ssh_slot

artifact_root="$(env_cfg ARTIFACT_ROOT)"
mkdir -p "$artifact_root"
ssh_copy_from "$(jq -r '.logs.serial_log' "$slot_json")" \
  "$artifact_root/qemu-serial.log"
sha256sum "$artifact_root/qemu-serial.log" > "$artifact_root/evidence-index.txt"
grep -q 'module inserted' "$artifact_root/qemu-serial.log" && module=yes || module=no
grep -q 'guest ready' "$artifact_root/qemu-serial.log" && ready=yes || ready=no
grep -q 'BUG: KASAN:' "$artifact_root/qemu-serial.log" && kasan=yes || kasan=no
printf 'module=%s\nready=%s\nkasan=%s\n' "$module" "$ready" "$kasan" \
  > "$artifact_root/evidence-status.txt"
cat "$artifact_root/evidence-status.txt"
