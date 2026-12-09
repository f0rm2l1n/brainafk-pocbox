#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work_root="$root/work"
baseline="$root/baseline"

test -d "$baseline" || { echo "missing baseline: $baseline" >&2; exit 2; }
mkdir -p "$work_root"

task_dir="$(mktemp -d "$work_root/task-XXXXXX")"
cleanup() { rm -rf -- "$task_dir"; }
trap cleanup ERR

# 简单起见先整体复制；内核/rootfs 等大文件建议改成只读符号链接。
cp -a "$baseline/." "$task_dir/"

# 如果项目根有复杂拓扑清单，一起复制到任务目录，方便 agent 读取。
if [ -f "$root/MACHINES.md" ]; then
  cp "$root/MACHINES.md" "$task_dir/MACHINES.md"
fi

printf 'task=%s\n' "$(basename "$task_dir")" > "$task_dir/.task-id"

trap - ERR
printf '%s\n' "$task_dir"
