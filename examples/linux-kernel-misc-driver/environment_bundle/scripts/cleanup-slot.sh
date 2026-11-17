#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
source "$script_dir/ssh-common.sh"
slot_json="$(env_cfg ENV_SLOT_JSON)"
test -n "$slot_json" || { echo "missing selected slot json" >&2; exit 2; }
artifact_root="$(env_cfg ARTIFACT_ROOT)"
slot_id="$(jq -r -s '.[0].slot_id // empty' "$slot_json")"
if [ -n "$artifact_root" ]; then
  mkdir -p "$artifact_root"
  "$bundle_root/scripts/ssh-exec.sh" pocenv-cleanup --slot "$slot_id" | tee "$artifact_root/cleanup.log"
else
  "$bundle_root/scripts/ssh-exec.sh" pocenv-cleanup --slot "$slot_id"
fi
