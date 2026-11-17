#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
source_file="${1:-${POCENV_ENV_SLOT_JSON:-$repo_root/slots/slots.jsonl}}"
selected="$(mktemp)"
trap 'rm -f "$selected"' EXIT
"$script_dir/select-slot.sh" "$source_file" "${SLOT_ID:-}" > "$selected"
export POCENV_ENV_SLOT_JSON="$selected"
slot_id="$(jq -r .slot_id "$selected")"
bundle_root="$repo_root/environment_bundle"
source "$bundle_root/lib/ssh-common.sh"
env_load_ssh_slot "$selected"
ssh_exec env \
  QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-600}" \
  QEMU_MEMORY_MB="${QEMU_MEMORY_MB:-1024}" \
  pocenv-run --slot "$slot_id"
