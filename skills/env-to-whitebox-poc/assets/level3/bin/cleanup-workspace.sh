#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work_root="$(cd "$root/work" && pwd)"
target="${1:?usage: cleanup-workspace.sh WORKSPACE_DIR}"

resolved="$(cd "$target" && pwd)"
case "$resolved" in
  "$work_root"/task-*) ;;
  *) echo "refusing to remove outside work root: $resolved" >&2; exit 2 ;;
esac

rm -rf -- "$resolved"
