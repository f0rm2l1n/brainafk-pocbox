#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$runtime_root/.env.runtime"
if [ ! -f "$env_file" ]; then
  echo ".env.runtime does not exist; run scripts/start-stack.sh first." >&2
  exit 1
fi
set -a
. "$env_file"
set +a

curl -fsS "http://127.0.0.1:${BACKEND_HOST_PORT}/api/health" >/dev/null
curl -kfsS "https://127.0.0.1:${FRONTEND_HOST_PORT}/" >/dev/null
curl -fsS "http://127.0.0.1:${PLUGIN_HOST_PORT}/system/health" >/dev/null
curl -fsS "http://127.0.0.1:${SANDBOX_GATEWAY_HOST_PORT}/health" >/dev/null
curl -fsS "http://127.0.0.1:${SANDBOX_SERVER_HOST_PORT}/health" >/dev/null
