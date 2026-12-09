#!/usr/bin/env bash
set -euo pipefail

slot_json="${BRAINAFK_ENV_SLOT_JSON:-}"
if [ "$#" -ge 1 ] && [ -f "$1" ] && jq -e -s 'length == 1 and (.[0].slot_id // "") != ""' "$1" >/dev/null 2>&1; then
  slot_json="$1"
  shift
fi
[ -n "$slot_json" ] && [ -f "$slot_json" ] || { echo "missing BRAINAFK_ENV_SLOT_JSON" >&2; exit 2; }

work_dir="$(jq -r '.work_dir // empty' "$slot_json")"
ws_port="$(jq -r '.ws_port // 28081' "$slot_json")"
[ -n "$work_dir" ] || { echo "missing work_dir in slot json" >&2; exit 2; }

bin_name="${1:-poc}"
poc_bin="$work_dir/build/$bin_name"
test -x "$poc_bin" || { echo "missing executable poc: $poc_bin" >&2; exit 2; }

mkdir -p "$work_dir/run"
run_log="$work_dir/run/run.log"
run_exit_file="$work_dir/run/run.exit"
lock_file="$work_dir/run/run.lock"

exec 9>"$lock_file"
flock -n 9 || { echo "slot already running" >&2; exit 3; }

set +e
LD_LIBRARY_PATH="$work_dir/build${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
POC_WS_PORT="$ws_port" \
ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:abort_on_error=1:symbolize=1}" \
  timeout "${POC_TIMEOUT_SECONDS:-30}" "$poc_bin" > "$run_log" 2>&1
rc=$?
set -e

printf '%s\n' "$rc" > "$run_exit_file"
if [ -n "${BRAINAFK_ARTIFACT_ROOT:-}" ]; then
  mkdir -p "$BRAINAFK_ARTIFACT_ROOT"
  cp "$run_log" "$BRAINAFK_ARTIFACT_ROOT/run.log"
fi

echo "run_exit=$rc"
echo "run_log=$run_log"
