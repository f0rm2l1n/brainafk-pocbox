#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
example_root="$(cd "$script_dir/.." && pwd)"
repo_root="$(cd "$example_root/../.." && pwd)"
validator="$repo_root/skills/env-to-zhongjing-poc/scripts/validate_deliverables.py"

test -f "$example_root/slots/slots.jsonl" || {
  echo "missing slots/slots.jsonl; run ./scripts/setup-devices.sh first" >&2
  exit 2
}

for bundle_name in urma-kernel umdk-overlay; do
  echo "=== validating bundle: $bundle_name ==="
  python3 "$validator" \
    --bundle-root "$example_root/bundles/$bundle_name" \
    --slots "$example_root/slots/slots.jsonl" \
    --run-healthcheck
done
