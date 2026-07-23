#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <poc-command> [args...]" >&2
  exit 64
fi

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export BRAINAFK_KERNEL_RUNTIME_ROOT="$runtime_root"

exec "$@"
