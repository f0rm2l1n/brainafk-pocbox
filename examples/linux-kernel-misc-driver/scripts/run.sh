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
"$bundle_root/scripts/ssh-exec.sh" env \
  QEMU_TIMEOUT_SECONDS="${QEMU_TIMEOUT_SECONDS:-120}" \
  QEMU_MEMORY_MB="${QEMU_MEMORY_MB:-1024}" \
  pocenv-run --slot "$slot_id"
