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
[ -f "$local_src" ] || { echo "missing local module source: $local_src" >&2; exit 2; }
for include_file in "${includes[@]}"; do
  [ -f "$include_file" ] || { echo "missing include file: $include_file" >&2; exit 2; }
done

remote_mod_src="/srv/pocenv/slots/$slot_id/mod_src"
remote_mod_in="/srv/pocenv/slots/$slot_id/mod_in"
kbuild_dir="/srv/pocenv/shared/kbuild"

ssh_exec test -d "$kbuild_dir/include/generated" || {
  echo "missing kbuild headers in container at $kbuild_dir; run scripts/prepare-kbuild.sh on host first" >&2
  exit 2
}

ssh_exec rm -rf "$remote_mod_src"
ssh_exec mkdir -p "$remote_mod_src" "$remote_mod_in"

scp_options=("${ssh_options[@]}")
for ((index = 0; index < ${#scp_options[@]}; index++)); do
  if [ "${scp_options[$index]}" = -p ]; then scp_options[$index]=-P; fi
done
if [ "${#includes[@]}" -gt 0 ]; then
  scp "${scp_options[@]}" "${includes[@]}" "$ssh_target:$remote_mod_src/"
fi
scp "${scp_options[@]}" "$local_src" "$ssh_target:$remote_mod_src/vuln_misc.c"

ssh_exec bash -lc "printf 'obj-m += vuln_misc.o\n' > '$remote_mod_src/Makefile' && make -C '$kbuild_dir' ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KBUILD_MODPOST_WARN=1 M='$remote_mod_src' modules && cp '$remote_mod_src/vuln_misc.ko' '$remote_mod_in/vuln_misc.ko'"
ssh_exec file "$remote_mod_in/vuln_misc.ko"
echo "built_module=$remote_mod_in/vuln_misc.ko"
