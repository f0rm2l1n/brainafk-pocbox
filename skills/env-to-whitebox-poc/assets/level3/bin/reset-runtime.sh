#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
runtime="${1:?usage: reset-runtime.sh RUNTIME_DIR}"
baseline="$root/baseline/runtime"

test -d "$baseline" || { echo "missing baseline runtime: $baseline" >&2; exit 2; }
case "$runtime" in
  /|"$root/baseline"|"$root/baseline/"*)
    echo "refusing to reset shared baseline: $runtime" >&2
    exit 2
    ;;
esac

"$root/bin/stop-runtime.sh" "$runtime"

parent="$(dirname "$runtime")"
mkdir -p "$parent"
tmp="$(mktemp -d "$parent/.reset.XXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT

cp -a "$baseline/." "$tmp/"
rm -rf -- "$runtime"
mv -- "$tmp" "$runtime"
trap - EXIT
