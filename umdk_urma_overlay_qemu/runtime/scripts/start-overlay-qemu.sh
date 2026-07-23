#!/usr/bin/env bash
set -euo pipefail

: "${OUTPUT_ROOT:?set OUTPUT_ROOT to the overlay runtime directory}"

if [[ ! -x "$OUTPUT_ROOT/start-qemu.sh" ]]; then
  echo "missing executable QEMU launcher: $OUTPUT_ROOT/start-qemu.sh" >&2
  exit 1
fi

exec "$OUTPUT_ROOT/start-qemu.sh"
