#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
example_root="$(cd "$script_dir/.." && pwd)"

rm -rf "$example_root/artifacts"
rm -f "$example_root/slots/slots.jsonl"
echo "teardown=ok"
