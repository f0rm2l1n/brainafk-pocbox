#!/usr/bin/env bash
# Show slot occupancy. Usage: slot-status.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
slots_dir="$root/slots"
locks_dir="$root/locks"

for slot_dir in "$slots_dir"/slot-*; do
  [ -d "$slot_dir" ] || continue
  name="$(basename "$slot_dir")"
  lock="$locks_dir/$name.lock"
  if [ -d "$lock" ]; then
    owner="$(sed -n 's/^owner=//p' "$lock/owner" 2>/dev/null | head -n1)"
    since="$(sed -n 's/^since=//p' "$lock/owner" 2>/dev/null | head -n1)"
    printf 'busy slot=%s owner=%s since=%s workdir=%s\n' \
      "$name" "${owner:-unknown}" "${since:-unknown}" "$slot_dir"
  else
    printf 'free slot=%s workdir=%s\n' "$name" "$slot_dir"
  fi
done
