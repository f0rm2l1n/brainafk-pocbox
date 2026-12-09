#!/usr/bin/env bash
# Release a claimed slot. Usage:
#   release-slot.sh SLOT [--owner NAME] [--force]
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
slot="${1:?usage: release-slot.sh SLOT [--owner NAME] [--force]}"
shift

owner="${TASK_ID:-${OWNER:-}}"
force=no
while [ "$#" -gt 0 ]; do
  case "$1" in
    --owner) owner="${2:?--owner requires a value}"; shift 2 ;;
    --force) force=yes; shift ;;
    *) echo "usage: release-slot.sh SLOT [--owner NAME] [--force]" >&2; exit 2 ;;
  esac
done

case "$slot" in
  slot-*) ;;
  *) echo "invalid slot name: $slot" >&2; exit 2 ;;
esac
[ -d "$root/slots/$slot" ] || { echo "unknown slot: $slot" >&2; exit 2; }

lock="$root/locks/$slot.lock"
[ -d "$lock" ] || { echo "slot is not claimed: $slot"; exit 0; }

current="$(sed -n 's/^owner=//p' "$lock/owner" 2>/dev/null | head -n1)"
if [ "$force" != yes ]; then
  [ -n "$owner" ] || { echo "set TASK_ID/OWNER or pass --owner (or --force)" >&2; exit 2; }
  [ "$current" = "$owner" ] || {
    echo "refusing to release $slot: owner is '${current:-unknown}', not '$owner'" >&2
    exit 2
  }
fi

rm -rf -- "$lock"
echo "released=$slot"
