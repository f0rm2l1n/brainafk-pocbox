#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-$(cd "$script_dir/.." && pwd)}"
source "$bundle_root/lib/ssh-common.sh"
env_load_ssh_slot
ssh_exec pocenv-healthcheck --slot "$slot_id"
