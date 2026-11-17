#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
docker compose -f "$repo_root/compose.yaml" down --remove-orphans
echo "teardown=ok"
