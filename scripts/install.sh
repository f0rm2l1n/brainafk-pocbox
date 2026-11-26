#!/usr/bin/env bash
set -euo pipefail

provider=both
while [ "$#" -gt 0 ]; do
  case "$1" in
    --provider)
      [ "$#" -ge 2 ] || { echo "--provider requires a value" >&2; exit 2; }
      provider="$2"
      shift 2
      ;;
    --provider=*)
      provider="${1#--provider=}"
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--provider opencode|xiaoo|both]"
      exit 0
      ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
case "$provider" in
  opencode|xiaoo|both) ;;
  *) echo "unsupported provider: $provider (expected opencode, xiaoo, or both)" >&2; exit 2 ;;
esac

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
python_bin="${PYTHON_BIN:-python3}"
opencode_version="${OPENCODE_VERSION:-1.18.5}"
npm_registry="${NPM_REGISTRY:-http://mirrors.tools.huawei.com/npm}"
venv_dir="$repo_root/.venv"
venv_python="$venv_dir/bin/python"
opencode_prefix="$repo_root/.local/opencode"
xiaoo_version=0.3.0
xiaoo_archive="$repo_root/resources/cli/xiaoo/linux-x86_64/xiaoo-v$xiaoo_version.xz"
xiaoo_prefix="$repo_root/.local/xiaoo"
xiaoo_bin="$xiaoo_prefix/bin/xiaoo"

command -v "$python_bin" >/dev/null || {
  echo "Python not found: $python_bin" >&2
  exit 2
}
"$python_bin" -c 'import sys; sys.exit(sys.version_info < (3, 12))' || {
  echo "Python 3.12 or newer is required; selected interpreter: $python_bin" >&2
  exit 2
}
if [ "$provider" = opencode ] || [ "$provider" = both ]; then
  command -v node >/dev/null || { echo "Node.js is required to install OpenCode" >&2; exit 2; }
  command -v npm >/dev/null || { echo "npm is required to install OpenCode" >&2; exit 2; }
  node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 18 ? 1 : 0)' || {
    echo "Node.js 18 or newer is required; found $(node --version)" >&2
    exit 2
  }
fi
if [ "$provider" = xiaoo ] || [ "$provider" = both ]; then
  command -v xz >/dev/null || { echo "xz is required to install xiaoO" >&2; exit 2; }
  command -v sha256sum >/dev/null || { echo "sha256sum is required to install xiaoO" >&2; exit 2; }
  [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || {
    echo "the bundled xiaoO CLI supports Linux x86_64 only" >&2
    exit 2
  }
  test -s "$xiaoo_archive" || { echo "missing bundled xiaoO archive: $xiaoo_archive" >&2; exit 2; }
fi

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

if [ "$provider" = opencode ] || [ "$provider" = both ]; then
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
fi

if [ "$provider" = xiaoo ] || [ "$provider" = both ]; then
  printf '%s  %s\n' \
    '60ad1d0abbcb22151afe318ec7b7903a18112bb2e7a3f33b06800c14c98b5163' \
    "$xiaoo_archive" | sha256sum --check --strict - >/dev/null
  mkdir -p "$xiaoo_prefix/bin"
  xiaoo_tmp="$(mktemp "$xiaoo_prefix/bin/.xiaoo.XXXXXX")"
  trap 'rm -f "$xiaoo_tmp"' EXIT
  xz -dc "$xiaoo_archive" > "$xiaoo_tmp"
  chmod 0755 "$xiaoo_tmp"
  printf '%s  %s\n' \
    '65c98bba842978eb15a3ca09b0908f427e8e4e9c1f0e6f612949a2c1b884c9ef' \
    "$xiaoo_tmp" | sha256sum --check --strict - >/dev/null
  mv -f "$xiaoo_tmp" "$xiaoo_bin"
  trap - EXIT
  "$xiaoo_bin" --cli --version >/dev/null
fi

echo "python=$($venv_python --version)"
echo "brainafk=$("$venv_python" -c 'from importlib.metadata import version; print(version("brainafk"))')"
if [ "$provider" = opencode ] || [ "$provider" = both ]; then
  echo "opencode=$installed_version"
  echo "opencode_path=$opencode_path"
fi
if [ "$provider" = xiaoo ] || [ "$provider" = both ]; then
  echo "xiaoo_release=$xiaoo_version"
  echo "xiaoo_path=$xiaoo_bin"
fi
echo "install=ok"
