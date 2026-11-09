#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
NW_ROOT="$(cd "$(cd "$ROOT/../.." && pwd)/../nazdikwala/backend" && pwd)"

ENV_FILE="${ACCEPTANCE_ENV_FILE:-$SCRIPT_DIR/.acceptance.env}"
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

BB_URL="${BB_DATABASE_URL:-$DATABASE_URL}"
NW_URL="${NW_DATABASE_URL:-$NAZDIKWALA_DATABASE_URL}"
BB_PORT="${BB_PORT:-3101}"
NW_PORT="${NW_PORT:-3102}"

ensure_db() {
  local url="$1"
  local name="${url##*/}"
  name="${name%%\?*}"
  psql -d postgres -v ON_ERROR_STOP=1 -c \
    "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${name}' AND pid <> pg_backend_pid();" \
    >/dev/null 2>&1 || true
  if ! psql -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '${name}'" | grep -q 1; then
    createdb "$name"
  fi
}

ensure_db "$BB_URL"
ensure_db "$NW_URL"

(
  cd "$ROOT"
  DATABASE_URL="$BB_URL" bun src/db/migrate.ts
)
(
  cd "$NW_ROOT"
  DATABASE_URL="$NW_URL" bun src/db/migrate.ts
)

(
  cd "$ROOT"
  export DATABASE_URL="$BB_URL"
  bun run "$SCRIPT_DIR/seed-acceptance-platform-secrets.ts"
)
(
  cd "$NW_ROOT"
  export DATABASE_URL="$NW_URL"
  export BILLING_BABA_API_BASE_URL="${BILLING_BABA_API_BASE_URL:-http://127.0.0.1:${BB_PORT}/api/v1}"
  bun run scripts/seed-acceptance-platform-secrets.ts
)

psql "$BB_URL" -v ON_ERROR_STOP=1 -f "$SCRIPT_DIR/reset-acceptance-bb-integration.sql"
psql "$NW_URL" -v ON_ERROR_STOP=1 -f "$SCRIPT_DIR/reset-acceptance-integration.sql"

if ! curl -sf "http://127.0.0.1:${BB_PORT}/health" >/dev/null 2>&1; then
  echo "prepare-acceptance-http: BB API not listening on :${BB_PORT} — start it first" >&2
  exit 1
fi
if ! curl -sf "http://127.0.0.1:${NW_PORT}/health" >/dev/null 2>&1; then
  echo "prepare-acceptance-http: NW API not listening on :${NW_PORT} — start it first" >&2
  exit 1
fi

echo "prepare-acceptance-http: DBs migrated, secrets seeded, integration state reset"
