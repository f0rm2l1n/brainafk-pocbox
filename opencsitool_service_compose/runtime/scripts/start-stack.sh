#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$runtime_root"

slug="$(basename "$runtime_root" | tr -c '[:alnum:]' '-' | tr '[:upper:]' '[:lower:]')"
project="${BRAINAFK_COMPOSE_PROJECT:-brainafk-opencsitool-${BRAINAFK_FINDING_ID:-$slug}-$$}"
env_file="$runtime_root/.env.runtime"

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
    printf 'REDIS_HOST_PORT=%s\n' "$(pick_port)"
    printf 'POSTGRES_HOST_PORT=%s\n' "$(pick_port)"
    printf 'BACKEND_HOST_PORT=%s\n' "$(pick_port)"
  } > "$env_file"
fi

project="$(env_get COMPOSE_PROJECT_NAME)"
mysql_host_port="$(env_get MYSQL_HOST_PORT)"
redis_host_port="$(env_get REDIS_HOST_PORT)"
postgres_host_port="$(env_get POSTGRES_HOST_PORT)"
backend_host_port="$(env_get BACKEND_HOST_PORT)"

compose=(
  docker compose
  --env-file "$env_file"
  -p "$project"
  -f "$runtime_root/compose.yaml"
)

bootstrap_mysql_log="$runtime_root/logs/bootstrap-mysql.log"
bootstrap_auth_log="$runtime_root/logs/bootstrap-auth.log"

"${compose[@]}" up -d mysql redis postgres
"$runtime_root/scripts/init-mysql.sh" | tee "$bootstrap_mysql_log"
"${compose[@]}" up -d backend
"${compose[@]}" exec -T backend sh -lc \
  'mkdir -p /runtime-data/skills /runtime-data/skill_git_archive /runtime-data/skill_security_scan && : > /runtime-data/skill_security_scan/.env'
"$runtime_root/scripts/prepare-auth-artifacts.sh" | tee "$bootstrap_auth_log"

cat > "$runtime_root/runtime-urls.json" <<JSON
{
  "compose_project": "$project",
  "backend_health_url": "http://127.0.0.1:${backend_host_port}/opencsitool/actuator/health",
  "backend_swagger_url": "http://127.0.0.1:${backend_host_port}/opencsitool/swagger-ui/index.html",
  "backend_base_url": "http://127.0.0.1:${backend_host_port}/opencsitool",
  "runtime_auth_path": "${runtime_root}/runtime-auth.json",
  "runtime_auth_env_path": "${runtime_root}/runtime-auth.env",
  "mysql_port": ${mysql_host_port},
  "redis_port": ${redis_host_port},
  "postgres_port": ${postgres_host_port}
}
JSON

"$runtime_root/scripts/health-check.sh"
cat "$runtime_root/runtime-urls.json"
