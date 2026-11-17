#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
source "$script_dir/ssh-common.sh"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and .[0].transport.kind == "ssh"' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
else
  slot_json="$(env_cfg ENV_SLOT_JSON)"
  [ -n "$slot_json" ] || { echo "usage: ssh-copy-to.sh [selected-slot.json] LOCAL_PATH REMOTE_DIR" >&2; exit 2; }
fi
env_load_ssh_slot "$slot_json"
[ "$#" -eq 2 ] || { echo "usage: ssh-copy-to.sh [selected-slot.json] LOCAL_PATH REMOTE_DIR" >&2; exit 2; }
local_path="$1"
remote_dir="$2"
test -f "$local_path" || { echo "missing local file: $local_path" >&2; exit 2; }
remote_dir="${remote_dir%/}"
[[ "$remote_dir" == /srv/pocenv/slots/"$slot_id"/poc_in ]] || { echo "remote copy target must be the slot's poc_in dir: $remote_dir" >&2; exit 2; }
scp_options=("${ssh_options[@]}")
for ((i=0; i<${#scp_options[@]}; i++)); do
  if [ "${scp_options[$i]}" = -p ]; then scp_options[$i]=-P; fi
done
scp "${scp_options[@]}" "$local_path" "$ssh_target:$remote_dir/"
