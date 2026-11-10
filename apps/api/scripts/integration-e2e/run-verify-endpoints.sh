#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
set -a
# shellcheck disable=SC1090
source "${ACCEPTANCE_ENV_FILE:-$SCRIPT_DIR/.acceptance.env}"
set +a

BB_PORT="${BB_PORT:-3101}"
NW_PORT="${NW_PORT:-3102}"

for p in "$BB_PORT" "$NW_PORT"; do
  lsof -tiTCP:"$p" -sTCP:LISTEN | xargs kill 2>/dev/null || true
done
sleep 0.5

cd "$(cd "$SCRIPT_DIR/../.." && pwd)"
export DATABASE_URL="$BB_DATABASE_URL" HOST=127.0.0.1 PORT="$BB_PORT" NODE_ENV=test \
  APP_NAME="Billing Baba API" API_PREFIX=/api/v1 LOG_LEVEL=error \
  ENABLE_DEV_LOGIN=true ENFORCE_ACCOUNT_LICENSE=false NOTIFICATION_PROVIDER=console MSG91_AUTH_KEY=test
nohup bun src/server.ts >/tmp/bb-acceptance.log 2>&1 &
BB_PID=$!

BB_REPO="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
NW_ROOT="$(cd "$BB_REPO/../nazdikwala/backend" && pwd)"
cd "$NW_ROOT"
export DATABASE_URL="$NW_DATABASE_URL" HOST=127.0.0.1 PORT="$NW_PORT" NODE_ENV=test API_ENV=local \
  MSG91_AUTH_KEY=test BILLING_BABA_API_BASE_URL="http://127.0.0.1:${BB_PORT}/api/v1"
nohup bun src/server.ts >/tmp/nw-acceptance.log 2>&1 &
NW_PID=$!

cleanup() {
  kill "$BB_PID" "$NW_PID" 2>/dev/null || true
}
trap cleanup EXIT

for _ in $(seq 1 60); do
  if python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${BB_PORT}/api/v1/health', timeout=2); urllib.request.urlopen('http://127.0.0.1:${NW_PORT}/health', timeout=2)" 2>/dev/null; then
    break
  fi
  sleep 0.5
done

cd "$(cd "$SCRIPT_DIR/../.." && pwd)"
DATABASE_URL="$BB_DATABASE_URL" bun run "$SCRIPT_DIR/seed-acceptance-platform-secrets.ts"
cd "$NW_ROOT"
DATABASE_URL="$NW_DATABASE_URL" BILLING_BABA_API_BASE_URL="http://127.0.0.1:${BB_PORT}/api/v1" \
  bun run scripts/seed-acceptance-platform-secrets.ts

psql "$BB_DATABASE_URL" -v ON_ERROR_STOP=1 -f "$SCRIPT_DIR/reset-acceptance-bb-integration.sql"
psql "$NW_DATABASE_URL" -v ON_ERROR_STOP=1 -f "$SCRIPT_DIR/reset-acceptance-integration.sql"

PYTHONUNBUFFERED=1 python3 "$SCRIPT_DIR/verify-integration-endpoints.py"
