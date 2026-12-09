#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
venv_python="$repo_root/.venv/bin/python"
opencode_bin="$repo_root/.local/opencode/bin/opencode"
xiaoo_bin="$repo_root/.local/xiaoo/bin/xiaoo"

test -x "$venv_python" || { echo "run ./scripts/install.sh first" >&2; exit 2; }
provider=opencode
args=("$@")
for ((index = 0; index < ${#args[@]}; index++)); do
  case "${args[$index]}" in
    --llm-provider)
      [ "$((index + 1))" -lt "${#args[@]}" ] || { echo "--llm-provider requires a value" >&2; exit 2; }
      provider="${args[$((index + 1))]}"
      ;;
    --llm-provider=*) provider="${args[$index]#--llm-provider=}" ;;
  esac
done
case "$provider" in
  opencode)
    test -x "$opencode_bin" || { echo "missing OpenCode; run ./scripts/install.sh" >&2; exit 2; }
    ;;
  xiaoo)
    test -x "$xiaoo_bin" || { echo "missing xiaoO; run ./scripts/install.sh" >&2; exit 2; }
    ;;
  *) echo "unsupported provider: $provider (expected opencode or xiaoo)" >&2; exit 2 ;;
esac
export PYTHONUTF8="${PYTHONUTF8:-1}"
export PATH="$(dirname "$xiaoo_bin"):$(dirname "$opencode_bin"):$PATH"
exec "$venv_python" "$repo_root/sdk/run_poc_task.py" "$@"
