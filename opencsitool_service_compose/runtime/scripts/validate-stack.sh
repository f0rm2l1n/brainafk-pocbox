#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export BRAINAFK_COMPOSE_PROJECT="brainafk-opencsitool-validate-$$"
cleanup() {
  "$runtime_root/scripts/stop-stack.sh" >/dev/null 2>&1 || true
  rm -f "$runtime_root/.env.runtime" "$runtime_root/runtime-urls.json"
}
trap cleanup EXIT
rm -f "$runtime_root/.env.runtime" "$runtime_root/runtime-urls.json"
"$runtime_root/scripts/start-stack.sh" >/dev/null
"$runtime_root/scripts/health-check.sh"
