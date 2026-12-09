#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"

rm -rf "$repo_root/artifacts"
rm -f "$repo_root/slots/slots.jsonl"
echo "teardown=ok"
