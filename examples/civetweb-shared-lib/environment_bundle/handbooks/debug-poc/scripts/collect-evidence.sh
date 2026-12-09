#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and (.[0].slot_id // "") != ""' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

slot_id="$(jq -r '.slot_id // empty' "$slot_json")"
work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
[ -n "$slot_id" ] && [ -n "$work_dir" ] || { echo "missing slot_id or work_dir" >&2; exit 2; }

artifact_root="${BRAINAFK_ARTIFACT_ROOT:-$work_dir/evidence}"
mkdir -p "$artifact_root"

run_log="$work_dir/run/run.log"
run_exit_file="$work_dir/run/run.exit"
test -f "$run_log" || { echo "missing run.log: $run_log" >&2; exit 2; }

cp "$run_log" "$artifact_root/run.log"
run_exit="$(cat "$run_exit_file" 2>/dev/null || echo unknown)"
has_asan=no
grep -q "ERROR: AddressSanitizer:" "$run_log" && has_asan=yes || true

cat > "$artifact_root/evidence-status.txt" <<EOF
slot_id=$slot_id
run_exit=$run_exit
asan=$has_asan
run_log=$artifact_root/run.log
EOF

cat "$artifact_root/evidence-status.txt"
cat "$artifact_root/run.log"
