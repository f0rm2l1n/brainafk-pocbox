#!/usr/bin/env bash
set -euo pipefail

find_euler_urma_runtime_resource_root() {
  local dir
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  while [[ "$dir" != "/" ]]; do
    if [[ -d "$dir/euler_urma_kasan_qemu/runtime" ]]; then
      printf '%s\n' "$dir/euler_urma_kasan_qemu/runtime"
      return 0
    fi
    if [[ -d "$dir/resources/environment_presets/euler_urma_kasan_qemu/runtime" ]]; then
      printf '%s\n' "$dir/resources/environment_presets/euler_urma_kasan_qemu/runtime"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  return 1
}

require_file() {
  local path="$1"
  local label="$2"

  if [[ ! -f "$path" ]]; then
    echo "missing $label: $path" >&2
    exit 1
  fi
}

require_dir() {
  local path="$1"
  local label="$2"

  if [[ ! -d "$path" ]]; then
    echo "missing $label: $path" >&2
    exit 1
  fi
}

read_sdk_abi_id() {
  local sdk="$1"
  local manifest="$sdk/abi-manifest.env"

  require_file "$manifest" "SDK ABI manifest"
  sed -n 's/^ABI_ID=//p' "$manifest" | head -n 1
}

assert_expected_abi() {
  local sdk="$1"
  local expected="${2:-}"
  local actual

  actual="$(read_sdk_abi_id "$sdk")"
  if [[ -n "$expected" && "$actual" != "$expected" ]]; then
    echo "SDK ABI mismatch: expected $expected, got $actual" >&2
    exit 1
  fi
}
