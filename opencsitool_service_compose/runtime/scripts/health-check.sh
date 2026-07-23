#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$runtime_root/.env.runtime"
if [ ! -f "$env_file" ]; then
  echo ".env.runtime does not exist; run scripts/start-stack.sh first." >&2
  exit 1
fi

env_get() {
  local key="$1"
  python3 - "$env_file" "$key" <<'PY'
from pathlib import Path
import sys

env_path = Path(sys.argv[1])
key = sys.argv[2]
value = ""
for raw_line in env_path.read_text(encoding="utf-8").splitlines():
    line = raw_line.strip()
    if not line or line.startswith("#") or "=" not in line:
        continue
    current_key, current_value = line.split("=", 1)
    if current_key == key:
        value = current_value
print(value)
PY
}

project="$(env_get COMPOSE_PROJECT_NAME)"
backend_host_port="$(env_get BACKEND_HOST_PORT)"
backend_health_url="http://127.0.0.1:${backend_host_port}/opencsitool/actuator/health"

for _ in $(seq 1 90); do
  if curl -fsS "$backend_health_url" >/dev/null; then
    exit 0
  fi
  sleep 2
done

docker compose --env-file "$env_file" -p "$project" -f "$runtime_root/compose.yaml" ps >&2 || true
docker compose --env-file "$env_file" -p "$project" -f "$runtime_root/compose.yaml" logs backend >&2 || true
exit 1
