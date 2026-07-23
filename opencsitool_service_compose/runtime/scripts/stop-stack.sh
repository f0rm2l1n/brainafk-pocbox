#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$runtime_root/.env.runtime"
example_env_file="$runtime_root/.env.runtime.example"
project="${BRAINAFK_COMPOSE_PROJECT:-}"
if [ -z "$project" ] && [ -f "$env_file" ]; then
  project="$(grep -E '^COMPOSE_PROJECT_NAME=' "$env_file" | tail -1 | cut -d= -f2-)"
fi
if [ -z "$project" ] && [ -f "$example_env_file" ]; then
  project="$(grep -E '^COMPOSE_PROJECT_NAME=' "$example_env_file" | tail -1 | cut -d= -f2-)"
fi
if [ -z "$project" ]; then
  echo "No compose project name found; nothing to stop." >&2
  exit 0
fi

compose_args=(-p "$project" -f "$runtime_root/compose.yaml")
if [ -f "$env_file" ]; then
  compose_args=(--env-file "$env_file" "${compose_args[@]}")
elif [ -f "$example_env_file" ]; then
  compose_args=(--env-file "$example_env_file" "${compose_args[@]}")
else
  echo "No compose env file found; stopping stack with explicit project only." >&2
fi

docker compose "${compose_args[@]}" down -v
