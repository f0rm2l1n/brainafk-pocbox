#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
venv_python="$repo_root/.venv/bin/python"
opencode_bin="$repo_root/.local/opencode/bin/opencode"

test -x "$venv_python" || { echo "run ./scripts/install.sh first" >&2; exit 2; }
test -x "$opencode_bin" || { echo "run ./scripts/install.sh first" >&2; exit 2; }
export PATH="$(dirname "$opencode_bin"):$PATH"
exec "$venv_python" "$repo_root/sdk/run_poc_task.py" "$@"
