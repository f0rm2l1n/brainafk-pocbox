#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
baseline="$root/baseline"
work_root="$root/work"

# 按实际环境修改需要的命令。
required_commands=(python3 jq)
recommended_commands=(rg curl tar xz file timeout flock gcc make)

test -d "$baseline" || { echo "missing baseline: $baseline" >&2; exit 1; }
test -d "$work_root" || { echo "missing work root: $work_root" >&2; exit 1; }
test -w "$work_root" || { echo "work root is not writable: $work_root" >&2; exit 1; }

for command_name in "${required_commands[@]}"; do
  command -v "$command_name" >/dev/null || {
    echo "missing command: $command_name" >&2
    exit 1
  }
done

for command_name in "${recommended_commands[@]}"; do
  command -v "$command_name" >/dev/null || {
    echo "warning: missing recommended tool: $command_name" >&2
  }
done

if [ -f "$baseline/SHA256SUMS" ]; then
  (cd "$baseline" && sha256sum --check --quiet SHA256SUMS)
fi

echo "healthcheck=ok"
