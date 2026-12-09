#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
shared_dir="$repo_root/artifacts/shared"
slots_dir="$repo_root/artifacts/slots"
inventory="$repo_root/slots/slots.jsonl"

for cmd in gcc make jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "missing required tool: $cmd" >&2; exit 2; }
done

mkdir -p "$shared_dir/src" "$shared_dir/include" "$shared_dir/build" "$slots_dir" "$repo_root/slots" "$repo_root/artifacts/evidence"
cp "$repo_root/Makefile" "$shared_dir/Makefile"
cp -a "$repo_root/src/." "$shared_dir/src/"
cp -a "$repo_root/include/." "$shared_dir/include/"
make -C "$shared_dir" clean >/dev/null 2>&1 || true
make -C "$shared_dir" TARGET="$shared_dir/build/libcivetweb.so"

inventory_tmp="$(mktemp "$repo_root/slots/.slots.jsonl.XXXXXX")"
trap 'rm -f "$inventory_tmp"' EXIT

for number in 1 2; do
  slot_id="civetweb-slot-$number"
  work_dir="$slots_dir/$slot_id"
  ws_port="$((28080 + number))"
  rm -rf -- "$work_dir"
  mkdir -p "$work_dir/src" "$work_dir/include" "$work_dir/build" "$work_dir/run" "$work_dir/evidence"
  cp "$shared_dir/Makefile" "$work_dir/Makefile"
  cp -a "$shared_dir/src/." "$work_dir/src/"
  cp -a "$shared_dir/include/." "$work_dir/include/"
  install -m 0755 "$shared_dir/build/libcivetweb.so" "$work_dir/build/libcivetweb.so"

  python3 - "$slot_id" "$work_dir" "$shared_dir" "$ws_port" >> "$inventory_tmp" <<'PY'
import json, sys
slot_id, work_dir, shared_dir, ws_port = sys.argv[1:]
print(json.dumps({
    "slot_id": slot_id,
    "transport": {"kind": "local"},
    "work_dir": work_dir,
    "shared_dir": shared_dir,
    "ws_port": int(ws_port),
}, ensure_ascii=False, separators=(",", ":")))
PY
done

mv -f "$inventory_tmp" "$inventory"
trap - EXIT

echo "setup=ok"
echo "slot_count=2"
echo "slots=$inventory"
