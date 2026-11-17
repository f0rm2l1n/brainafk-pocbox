#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
source "$script_dir/ssh-common.sh"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and .[0].transport.kind == "ssh"' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
else
  slot_json="$(env_cfg ENV_SLOT_JSON)"
  [ -n "$slot_json" ] || { echo "usage: ssh-copy-from.sh [selected-slot.json] REMOTE_PATH LOCAL_PATH" >&2; exit 2; }
fi
env_load_ssh_slot "$slot_json"
[ "$#" -eq 2 ] || { echo "usage: ssh-copy-from.sh [selected-slot.json] REMOTE_PATH LOCAL_PATH" >&2; exit 2; }
remote_path="$1"
local_path="$2"
[[ "$remote_path" == /srv/pocenv/slots/"$slot_id"/* ]] || { echo "remote evidence path is outside selected slot: $remote_path" >&2; exit 2; }
mkdir -p "$(dirname "$local_path")"
scp_options=("${ssh_options[@]}")
for ((i=0; i<${#scp_options[@]}; i++)); do
  if [ "${scp_options[$i]}" = -p ]; then scp_options[$i]=-P; fi
done
scp "${scp_options[@]}" "$ssh_target:$remote_path" "$local_path"
