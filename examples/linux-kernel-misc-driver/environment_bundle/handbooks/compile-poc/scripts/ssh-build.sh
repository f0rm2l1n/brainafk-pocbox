#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
bundle_root="${BRAINAFK_ENV_BUNDLE_ROOT:-$(cd "$script_dir/../../.." && pwd)}"
source "$bundle_root/lib/ssh-common.sh"

if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and .[0].transport.kind == "ssh"' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
else
  slot_json="$(env_cfg ENV_SLOT_JSON)"
fi
[ -n "$slot_json" ] || { echo "missing selected slot json" >&2; exit 2; }
env_load_ssh_slot "$slot_json"

includes=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --include)
      [ "$#" -ge 2 ] || { echo "--include requires a file" >&2; exit 2; }
      includes+=("$2")
      shift 2
      ;;
    *) break ;;
  esac
done
local_src="${1:-}"
remote_name="${2:-poc}"
[ -f "$local_src" ] || { echo "missing local source: $local_src" >&2; exit 2; }
[[ "$remote_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "invalid remote name: $remote_name" >&2; exit 2; }
for include_file in "${includes[@]}"; do
  [ -f "$include_file" ] || { echo "missing include file: $include_file" >&2; exit 2; }
done

remote_dir="/srv/pocenv/slots/$slot_id/poc_in"
remote_include_dir="/srv/pocenv/slots/$slot_id/src"
remote_src="/tmp/$slot_id-$remote_name.c"
remote_bin="$remote_dir/$remote_name"
ssh_exec mkdir -p "$remote_dir" "$remote_include_dir"

scp_options=("${ssh_options[@]}")
for ((index = 0; index < ${#scp_options[@]}; index++)); do
  if [ "${scp_options[$index]}" = -p ]; then scp_options[$index]=-P; fi
done
if [ "${#includes[@]}" -gt 0 ]; then
  scp "${scp_options[@]}" "${includes[@]}" "$ssh_target:$remote_include_dir/"
fi
scp "${scp_options[@]}" "$local_src" "$ssh_target:$remote_src"
ssh_exec aarch64-linux-gnu-gcc -static -O2 "-I$remote_include_dir" \
  -o "$remote_bin" "$remote_src"
ssh_exec file "$remote_bin"
echo "built=$remote_bin"
