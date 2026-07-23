#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$runtime_root"

slug="$(basename "$runtime_root" | tr -c '[:alnum:]' '-' | tr '[:upper:]' '[:lower:]')"
project="${BRAINAFK_COMPOSE_PROJECT:-brainafk-studio-${BRAINAFK_FINDING_ID:-$slug}-$$}"
env_file="$runtime_root/.env.runtime"

pick_port() {
  python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
}

if [ ! -f "$env_file" ]; then
  {
    [ -f "$runtime_root/.env.runtime.example" ] && cat "$runtime_root/.env.runtime.example"
    printf 'COMPOSE_PROJECT_NAME=%s\n' "$project"
    printf 'MYSQL_HOST_PORT=%s\n' "$(pick_port)"
    printf 'BACKEND_HOST_PORT=%s\n' "$(pick_port)"
    printf 'FRONTEND_HOST_PORT=%s\n' "$(pick_port)"
    printf 'PLUGIN_HOST_PORT=%s\n' "$(pick_port)"
    printf 'SANDBOX_GATEWAY_HOST_PORT=%s\n' "$(pick_port)"
    printf 'SANDBOX_SERVER_HOST_PORT=%s\n' "$(pick_port)"
  } > "$env_file"
fi

set -a
. "$env_file"
set +a
project="${COMPOSE_PROJECT_NAME:-$project}"

docker compose --env-file "$env_file" -p "$project" -f "$runtime_root/compose.yaml" up -d

cat > "$runtime_root/runtime-urls.json" <<JSON
{
  "compose_project": "$project",
  "frontend_url": "https://127.0.0.1:${FRONTEND_HOST_PORT}/",
  "backend_url": "http://127.0.0.1:${BACKEND_HOST_PORT}/api/health",
  "plugin_health_url": "http://127.0.0.1:${PLUGIN_HOST_PORT}/system/health",
  "sandbox_gateway_health_url": "http://127.0.0.1:${SANDBOX_GATEWAY_HOST_PORT}/health",
  "sandbox_server_health_url": "http://127.0.0.1:${SANDBOX_SERVER_HOST_PORT}/health"
}
JSON

"$runtime_root/scripts/health-check.sh"
cat "$runtime_root/runtime-urls.json"
