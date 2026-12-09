#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-${1:-}}"
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
[ -n "$work_dir" ] || { echo "missing work_dir in slot json" >&2; exit 2; }

mkdir -p "$work_dir/runtime" "$work_dir/modules" "$work_dir/poc_in" \
  "$work_dir/mod_in" "$work_dir/mod_src" "$work_dir/run" "$work_dir/evidence"
echo "activate=ok work_dir=$work_dir"
