#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
source "$script_dir/ssh-common.sh"

# Usage: ssh-build.sh [selected-slot.json] [--include LOCAL_FILE]... LOCAL_SRC [REMOTE_NAME]
#
# Compiles LOCAL_SRC with the complete Debian cross toolchain that lives on the
# remote slot HOST, and leaves the resulting static aarch64 ELF in the selected
# slot's poc_in directory (the guest runs a file named "poc" when present, so
# REMOTE_NAME defaults to "poc").
#
# Why: the SDK host's own aarch64-linux-gnu-gcc may be a bare-metal toolchain
# without a libc sysroot (missing <fcntl.h>, crt1.o), while the slot host
# container ships gcc-aarch64-linux-gnu + libc6-dev-arm64-cross. This helper
# keeps builds on the slot host and stages the artifact inside the leased slot.
#
# --include copies a local header (repeatable) next to the remote source and
# adds its directory to the compiler include path.
slot_json=""
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and .[0].transport.kind == "ssh"' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
slot_json="${slot_json:-$(env_cfg ENV_SLOT_JSON)}"
[ -n "$slot_json" ] || { echo "usage: ssh-build.sh [selected-slot.json] [--include LOCAL_FILE]... LOCAL_SRC [REMOTE_NAME]" >&2; exit 2; }
env_load_ssh_slot "$slot_json"

includes=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --include)
      [ "$#" -ge 2 ] || { echo "--include requires a file argument" >&2; exit 2; }
      includes+=("$2")
      shift 2
      ;;
    --) shift; break ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) break ;;
  esac
done
local_src="${1:-}"
remote_name="${2:-poc}"
[ -n "$local_src" ] || { echo "usage: ssh-build.sh [selected-slot.json] [--include LOCAL_FILE]... LOCAL_SRC [REMOTE_NAME]" >&2; exit 2; }
test -f "$local_src" || { echo "missing local source file: $local_src" >&2; exit 2; }
case "$remote_name" in
  */*|'') echo "REMOTE_NAME must be a plain file name: $remote_name" >&2; exit 2 ;;
esac
for inc in "${includes[@]}"; do
  test -f "$inc" || { echo "missing include file: $inc" >&2; exit 2; }
done

remote_dir="/srv/pocenv/slots/$slot_id/poc_in"
remote_inc="/srv/pocenv/slots/$slot_id/src"
remote_src="/tmp/$slot_id-$remote_name.c"
remote_bin="$remote_dir/$remote_name"

scp_options=("${ssh_options[@]}")
for ((i=0; i<${#scp_options[@]}; i++)); do
  if [ "${scp_options[$i]}" = -p ]; then scp_options[$i]=-P; fi
done

ssh "${ssh_options[@]}" "$ssh_target" -- \
  "mkdir -p '$remote_dir' '$remote_inc'"
if [ "${#includes[@]}" -gt 0 ]; then
  scp "${scp_options[@]}" "${includes[@]}" "$ssh_target:$remote_inc/"
fi
scp "${scp_options[@]}" "$local_src" "$ssh_target:$remote_src"
ssh "${ssh_options[@]}" "$ssh_target" -- \
  "aarch64-linux-gnu-gcc -static -O2 -I'$remote_inc' -o '$remote_bin' '$remote_src' && file '$remote_bin'"
echo "built=$remote_bin"