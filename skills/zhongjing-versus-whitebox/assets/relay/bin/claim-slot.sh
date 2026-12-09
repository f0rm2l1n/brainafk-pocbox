#!/usr/bin/env bash
# Atomically claim one free slot. Usage:
#   claim-slot.sh [--owner NAME] [--wait SECONDS]
# Prints "slot=<name>" and "workdir=<path>" on success.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
slots_dir="$root/slots"
locks_dir="$root/locks"
owner="${TASK_ID:-${OWNER:-$$}}"
wait_seconds=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --owner) owner="${2:?--owner requires a value}"; shift 2 ;;
    --wait) wait_seconds="${2:?--wait requires seconds}"; shift 2 ;;
    *) echo "usage: claim-slot.sh [--owner NAME] [--wait SECONDS]" >&2; exit 2 ;;
  esac
done
[[ "$wait_seconds" =~ ^[0-9]+$ ]] || { echo "--wait must be an integer" >&2; exit 2; }

mkdir -p "$locks_dir"
deadline=$(( $(date +%s) + wait_seconds ))

while :; do
  found=no
  for slot_dir in "$slots_dir"/slot-*; do
    [ -d "$slot_dir" ] || continue
    found=yes
    name="$(basename "$slot_dir")"
    lock="$locks_dir/$name.lock"
    if mkdir -- "$lock" 2>/dev/null; then
      {
        printf 'owner=%s\n' "$owner"
        printf 'pid=%s\n' "$$"
        printf 'since=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      } > "$lock/owner"
      printf 'slot=%s\n' "$name"
      printf 'workdir=%s\n' "$slot_dir"
      exit 0
    fi
  done

  [ "$found" = yes ] || { echo "no slots found under $slots_dir" >&2; exit 2; }
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "all slots busy:" >&2
    for lock in "$locks_dir"/*.lock; do
      [ -d "$lock" ] || continue
      printf '  %s owner=%s since=%s\n' \
        "$(basename "$lock" .lock)" \
        "$(sed -n 's/^owner=//p' "$lock/owner" 2>/dev/null | head -n1)" \
        "$(sed -n 's/^since=//p' "$lock/owner" 2>/dev/null | head -n1)" >&2
    done
    exit 1
  fi
  sleep 2
done
