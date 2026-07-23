#!/usr/bin/env bash
set -euo pipefail

runtime_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$runtime_root/.env.runtime"
auth_json="$runtime_root/runtime-auth.json"
auth_env="$runtime_root/runtime-auth.env"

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
jwt_secret="$(env_get JWT_SECRET)"
backend_port="$(env_get BACKEND_HOST_PORT)"
compose=(
  docker compose
  --env-file "$env_file"
  -p "$project"
  -f "$runtime_root/compose.yaml"
)

auth_payload="$(
  JWT_SECRET="$jwt_secret" python3 - <<'PY'
import base64
import hashlib
import hmac
import json
import os
import time
import uuid

secret = os.environ["JWT_SECRET"].encode("utf-8")
user_id = "brainafk-opencsi-user-0001"
account_id = "brainafk-gitcode-account"
session_id = uuid.uuid4().hex
issued_at = int(time.time())
expires_at = issued_at + 3600

def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")

header = {"alg": "HS256", "typ": "JWT"}
payload = {
    "iss": "OpenCsitool.com",
    "iat": issued_at,
    "exp": expires_at,
    "userId": user_id,
    "sessionId": session_id,
    "accountId": account_id,
}
signing_input = f"{b64url(json.dumps(header, separators=(',', ':')).encode())}.{b64url(json.dumps(payload, separators=(',', ':')).encode())}"
signature = hmac.new(secret, signing_input.encode("ascii"), hashlib.sha256).digest()
token = f"{signing_input}.{b64url(signature)}"
print(json.dumps({
    "token": token,
    "session_id": session_id,
    "user_id": user_id,
    "account_id": account_id,
}, separators=(",", ":")))
PY
)"

session_id="$(python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["session_id"])' <<<"$auth_payload")"
jwt_token="$(python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["token"])' <<<"$auth_payload")"

"${compose[@]}" exec -T redis sh -lc \
  'exec redis-cli -a "$REDIS_PASSWORD" SETEX "userIdToken-'"$session_id"'" 3600 "'"$jwt_token"'"' >/dev/null

python3 - "$auth_json" "$auth_env" "$backend_port" "$auth_payload" <<'PY'
import json
import sys
from pathlib import Path

auth_json = Path(sys.argv[1])
auth_env = Path(sys.argv[2])
backend_port = sys.argv[3]
payload = json.loads(sys.argv[4])

cookie_header = f"token={payload['token']}"
document = {
    "user_id": payload["user_id"],
    "account_id": payload["account_id"],
    "session_id": payload["session_id"],
    "jwt_token": payload["token"],
    "cookie_name": "token",
    "cookie_header": cookie_header,
    "authorization_header": f"Bearer {payload['token']}",
    "backend_base_url": f"http://127.0.0.1:{backend_port}/opencsitool",
    "suggested_user_email": "brainafk.opencsi@example.com",
    "seeded_code_access_token_id": 900001,
    "seeded_sync_repo_config_id": 900001,
    "seeded_market_repo_id": 900001,
}
auth_json.write_text(json.dumps(document, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
auth_env.write_text(
    "\n".join(
        [
            f"BRAINAFK_OPENCSITOOL_USER_ID={payload['user_id']}",
            f"BRAINAFK_OPENCSITOOL_ACCOUNT_ID={payload['account_id']}",
            f"BRAINAFK_OPENCSITOOL_SESSION_ID={payload['session_id']}",
            f"BRAINAFK_OPENCSITOOL_JWT={payload['token']}",
            f"BRAINAFK_OPENCSITOOL_COOKIE_HEADER={cookie_header}",
            f"BRAINAFK_OPENCSITOOL_AUTHORIZATION_HEADER=Bearer {payload['token']}",
        ]
    )
    + "\n",
    encoding="utf-8",
)
PY

echo "[bootstrap:auth] wrote $auth_json and $auth_env"
