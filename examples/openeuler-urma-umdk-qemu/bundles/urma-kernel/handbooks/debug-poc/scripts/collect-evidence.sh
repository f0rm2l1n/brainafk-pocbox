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

serial_log="$work_dir/run/qemu-serial.log"
test -f "$serial_log" || { echo "missing qemu-serial.log: $serial_log" >&2; exit 2; }

cp "$serial_log" "$artifact_root/qemu-serial.log"
run_exit="$(cat "$work_dir/run/run.exit" 2>/dev/null || echo unknown)"
has_kasan=no
has_urma=no
grep -q "BUG: KASAN:" "$serial_log" && has_kasan=yes || true
grep -qE "brainafk_urma0|urma_sim" "$serial_log" && has_urma=yes || true

cat > "$artifact_root/evidence-status.txt" <<EOF
slot_id=$slot_id
run_exit=$run_exit
urma_ready=$has_urma
kasan=$has_kasan
serial_log=$artifact_root/qemu-serial.log
EOF

cat "$artifact_root/evidence-status.txt"
tail -n 60 "$artifact_root/qemu-serial.log"
