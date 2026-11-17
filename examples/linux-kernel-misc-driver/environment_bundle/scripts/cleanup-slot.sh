#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-$(cd "$script_dir/.." && pwd)}"
source "$bundle_root/lib/ssh-common.sh"
env_load_ssh_slot

artifact_root="$(env_cfg ARTIFACT_ROOT)"
if [ -n "$artifact_root" ]; then
  mkdir -p "$artifact_root"
  ssh_exec pocenv-cleanup --slot "$slot_id" | tee "$artifact_root/cleanup.log"
else
  ssh_exec pocenv-cleanup --slot "$slot_id"
fi
