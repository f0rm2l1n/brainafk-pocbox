#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
python_bin="${PYTHON_BIN:-python3}"
opencode_version="${OPENCODE_VERSION:-1.18.5}"
npm_registry="${NPM_REGISTRY:-http://mirrors.tools.huawei.com/npm}"
venv_dir="$repo_root/.venv"
venv_python="$venv_dir/bin/python"
opencode_prefix="$repo_root/.local/opencode"

command -v "$python_bin" >/dev/null || {
  echo "Python not found: $python_bin" >&2
  exit 2
}
"$python_bin" -c 'import sys; sys.exit(sys.version_info < (3, 12))' || {
  echo "Python 3.12 or newer is required; selected interpreter: $python_bin" >&2
  exit 2
}
command -v node >/dev/null || { echo "Node.js is required (the scheduler worker uses Node 18.19.1)" >&2; exit 2; }
command -v npm >/dev/null || { echo "npm is required" >&2; exit 2; }
node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 18 ? 1 : 0)' || {
  echo "Node.js 18 or newer is required; found $(node --version)" >&2
  exit 2
}

shopt -s nullglob
wheels=("$repo_root"/resources/brainafk-*.whl)
[ "${#wheels[@]}" -eq 1 ] || {
  echo "expected exactly one resources/brainafk-*.whl, found ${#wheels[@]}" >&2
  exit 2
}

if [ -e "$venv_dir" ] && [ ! -x "$venv_python" ]; then
  echo "existing venv is incomplete: $venv_dir" >&2
  exit 2
fi
if [ ! -x "$venv_python" ]; then
  "$python_bin" -m venv "$venv_dir" || {
    echo "could not create venv; install the OS package that provides python3-venv" >&2
    exit 2
  }
fi
"$venv_python" -c 'import sys; sys.exit(sys.version_info < (3, 12))' || {
  echo "the existing venv uses Python older than 3.12: $venv_python" >&2
  exit 2
}

pip_args=(--disable-pip-version-check)
if [ -n "${PIP_TRUSTED_HOST:-}" ]; then
  pip_args+=(--trusted-host "$PIP_TRUSTED_HOST")
fi
"$venv_python" -m pip install "${pip_args[@]}" "${wheels[0]}"
"$venv_python" -c 'from brainafk.sdk import BrainAFKPocEngine'

mkdir -p "$opencode_prefix"
npm install --global --prefix "$opencode_prefix" \
  --registry="$npm_registry" "opencode-ai@$opencode_version"
opencode_path="$opencode_prefix/bin/opencode"
test -x "$opencode_path" || { echo "npm did not install $opencode_path" >&2; exit 2; }
installed_version="$("$opencode_path" --version)"
[ "$installed_version" = "$opencode_version" ] || {
  echo "expected OpenCode $opencode_version, found $installed_version" >&2
  exit 2
}

echo "python=$($venv_python --version)"
echo "brainafk=$("$venv_python" -c 'from importlib.metadata import version; print(version("brainafk"))')"
echo "opencode=$installed_version"
echo "opencode_path=$opencode_path"
echo "install=ok"
