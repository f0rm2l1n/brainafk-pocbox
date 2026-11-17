#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
source "$script_dir/ssh-common.sh"
# First positional arg is the selected-slot JSON only when it actually is one
# (callers such as hooks rely on $POCENV_ENV_SLOT_JSON and pass a command in
# $1). Detect by content, never by "is a file", because a local PoC path can
# also be a regular file.
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and .[0].transport.kind == "ssh"' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
else
  slot_json="$(env_cfg ENV_SLOT_JSON)"
  [ -n "$slot_json" ] || { echo "usage: ssh-exec.sh [selected-slot.json] COMMAND [ARG...]" >&2; exit 2; }
fi
env_load_ssh_slot "$slot_json"
[ "$#" -gt 0 ] || { echo "usage: ssh-exec.sh [selected-slot.json] COMMAND [ARG...]" >&2; exit 2; }
printf -v remote_command '%q ' "$@"
ssh "${ssh_options[@]}" "$ssh_target" -- "$remote_command"
