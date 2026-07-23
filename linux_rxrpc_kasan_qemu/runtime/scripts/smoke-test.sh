#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
launcher="$runtime_root/start-qemu.sh"
if [[ ! -x "$launcher" ]]; then
  echo "Missing launcher: $launcher" >&2
  exit 66
fi

tmp_log="$(mktemp)"
trap 'rm -f "$tmp_log"' EXIT

if "$launcher" --timeout 25 --serial-log "$tmp_log" >/dev/null 2>&1; then
  true
fi

if grep -q "BrainAFK Linux 7.0-rc3 RxRPC KASAN initramfs ready" "$tmp_log" &&
   grep -q "BrainAFK RxRPC loopback ready" "$tmp_log"; then
  echo "Kernel/QEMU smoke test passed."
  exit 0
fi

echo "Kernel/QEMU smoke test failed. Serial log:" >&2
sed -n '1,200p' "$tmp_log" >&2
exit 1
