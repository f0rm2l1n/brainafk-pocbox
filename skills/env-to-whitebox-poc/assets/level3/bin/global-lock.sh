#!/usr/bin/env bash
# Serialize a global operation (module load, port bind, shared service) across tasks.
# Usage: global-lock.sh <command...>
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
lock="$root/work/.global.lock"
wait_seconds="${LOCK_TIMEOUT:-60}"

[ "$#" -gt 0 ] || { echo "usage: global-lock.sh <command...>" >&2; exit 2; }
mkdir -p "$root/work"
exec 9>"$lock"
flock -w "$wait_seconds" 9 || { echo "global lock timeout after ${wait_seconds}s" >&2; exit 1; }
"$@"
