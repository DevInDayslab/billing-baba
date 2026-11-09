#!/usr/bin/env bash
set -euo pipefail

export REQUIRE_INTEGRATION_ACCEPTANCE=1

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
NW_ROOT="$(cd "$(cd "$ROOT/../.." && pwd)/../nazdikwala/backend" 2>/dev/null && pwd || true)"

ENV_FILE="${ACCEPTANCE_ENV_FILE:-$SCRIPT_DIR/.acceptance.env}"
RUN_DIR="${TMPDIR:-/tmp}/bb-nw-integration-acceptance-$$"
PID_FILE="$RUN_DIR/pids"
BB_ENV_BACKUP=""

mkdir -p "$RUN_DIR"

cleanup() {
  local code=$?
  set +e
  if [[ -f "$PID_FILE" ]]; then
    while read -r label pid; do
      [[ -n "${pid:-}" ]] || continue
      if kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
      fi
    done <"$PID_FILE"
  fi
  if [[ -n "$BB_ENV_BACKUP" && -f "$BB_ENV_BACKUP" ]]; then
    mv -f "$BB_ENV_BACKUP" "$ROOT/.env"
  fi
  rm -rf "$RUN_DIR"
  exit "$code"
}
trap cleanup EXIT INT TERM

load_env_file() {
  if [[ ! -f "$ENV_FILE" ]]; then
    echo "integration-acceptance: missing env file $ENV_FILE" >&2
    exit 1
  fi
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
}

assert_acceptance_database_url() {
  local url="$1"
  local label="$2"
  if [[ -z "$url" ]]; then
    echo "integration-acceptance: missing $label" >&2
    exit 1
  fi
  if [[ "${INTEGRATION_ACCEPTANCE_ALLOW_ANY:-}" == "1" ]]; then
    return 0
  fi
  local db_name="${url##*/}"
  db_name="${db_name%%\?*}"
  if [[ ! "$db_name" =~ integration_acceptance|_fresh_acceptance|_fresh_migrate ]]; then
    echo "integration-acceptance: refusing $label (db=$db_name); set INTEGRATION_ACCEPTANCE_ALLOW_ANY=1 to override" >&2
    exit 1
  fi
}

listener_pids() {
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -ti ":$port" 2>/dev/null || true
  fi
}

ensure_port_free() {
  local port="$1"
  local pids
  pids="$(listener_pids "$port" | tr '\n' ' ')"
  if [[ -z "${pids// }" ]]; then
    return 0
  fi
  if [[ "${INTEGRATION_ACCEPTANCE_KILL_PORTS:-}" == "1" ]]; then
    for pid in $pids; do
      if ps -p "$pid" -o command= 2>/dev/null | grep -qE 'bun|node'; then
        kill "$pid" 2>/dev/null || true
      else
        echo "integration-acceptance: port $port in use by non-bun pid $pid (refusing to kill)" >&2
        exit 1
      fi
    done
    sleep 1
    return 0
  fi
  echo "integration-acceptance: port $port already in use (pids:$pids); set INTEGRATION_ACCEPTANCE_KILL_PORTS=1 to clear bun listeners" >&2
  exit 1
}

wait_health() {
  local url="$1"
  local tries="${2:-60}"
  local i=0
  while (( i < tries )); do
    if curl -sf "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.5
    i=$((i + 1))
  done
  echo "integration-acceptance: health check failed for $url" >&2
  exit 1
}

seed_platform_secrets() {
  (
    cd "$ROOT"
    export DATABASE_URL="${DATABASE_URL:-$BB_DATABASE_URL}"
    export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
    export INTEGRATION_SECRET_ENCRYPTION_KEY
    bun run "$SCRIPT_DIR/seed-acceptance-platform-secrets.ts"
  )
  if [[ -d "$NW_ROOT" ]]; then
    (
      cd "$NW_ROOT"
      export DATABASE_URL="${NAZDIKWALA_DATABASE_URL:-}"
      export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
      export BILLING_BABA_INTEGRATION_PLATFORM_SECRET
      export INTEGRATION_SECRET_ENCRYPTION_KEY
      bun run scripts/seed-acceptance-platform-secrets.ts
    )
  fi
}

issue_tokens() {
  eval "$(
    cd "$ROOT"
    export DATABASE_URL="$BB_DATABASE_URL"
    export JWT_SECRET JWT_REFRESH_SECRET ENABLE_DEV_LOGIN ENFORCE_ACCOUNT_LICENSE
    bun run "$SCRIPT_DIR/issue-acceptance-tokens.ts"
  )"
  if [[ -d "$NW_ROOT" ]]; then
    eval "$(
      cd "$NW_ROOT"
      export DATABASE_URL="$NAZDIKWALA_DATABASE_URL"
      export JWT_SECRET="${JWT_SECRET:-acceptance-jwt-secret-min-32-chars-long}"
      export MSG91_AUTH_KEY="${MSG91_AUTH_KEY:-test-msg91-key}"
      bun run scripts/issue-acceptance-vendor-jwt.ts
    )"
  fi
}

load_env_file

BB_DATABASE_URL="${BB_DATABASE_URL:-${DATABASE_URL:-}}"
export DATABASE_URL="$BB_DATABASE_URL"
export NAZDIKWALA_DATABASE_URL="${NW_DATABASE_URL:-${NAZDIKWALA_DATABASE_URL:-}}"

required=(
  DATABASE_URL
  NAZDIKWALA_DATABASE_URL
  INTEGRATION_SECRET_ENCRYPTION_KEY
  NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
  BILLING_BABA_INTEGRATION_PLATFORM_SECRET
  JWT_SECRET
)
for key in "${required[@]}"; do
  if [[ -z "${!key:-}" ]]; then
    echo "integration-acceptance: missing required env $key" >&2
    exit 1
  fi
done

assert_acceptance_database_url "$DATABASE_URL" "BB DATABASE_URL"
assert_acceptance_database_url "$NAZDIKWALA_DATABASE_URL" "NAZDIKWALA_DATABASE_URL"

BB_PORT="${BB_PORT:-3101}"
NW_PORT="${NW_PORT:-3102}"
export BB_E2E_URL="${BB_E2E_URL:-http://127.0.0.1:${BB_PORT}/api/v1}"
export BILLING_BABA_E2E_URL="${BILLING_BABA_E2E_URL:-$BB_E2E_URL}"
export NAZDIKWALA_E2E_URL="${NAZDIKWALA_E2E_URL:-http://127.0.0.1:${NW_PORT}/v1}"
export BILLING_BABA_API_BASE_URL="${BILLING_BABA_API_BASE_URL:-$BB_E2E_URL}"

terminate_db_sessions() {
  local db_name="$1"
  psql -d postgres -v ON_ERROR_STOP=1 -c \
    "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${db_name}' AND pid <> pg_backend_pid();" \
    >/dev/null 2>&1 || true
}

if [[ "${RECREATE_ACCEPTANCE_DBS:-}" == "1" ]]; then
  bb_db="${DATABASE_URL##*/}"; bb_db="${bb_db%%\?*}"
  nw_db="${NAZDIKWALA_DATABASE_URL##*/}"; nw_db="${nw_db%%\?*}"
  terminate_db_sessions "$bb_db"
  terminate_db_sessions "$nw_db"
  dropdb --if-exists "$bb_db" && createdb "$bb_db"
  dropdb --if-exists "$nw_db" && createdb "$nw_db"
fi

echo "integration-acceptance: migrating BB..."
(
  cd "$ROOT"
  export DATABASE_URL="$BB_DATABASE_URL"
  bun src/db/migrate.ts
)

if [[ -d "$NW_ROOT" ]]; then
  echo "integration-acceptance: migrating NW..."
  (
    cd "$NW_ROOT"
    export DATABASE_URL="$NAZDIKWALA_DATABASE_URL"
    bun src/db/migrate.ts
  )
else
  echo "integration-acceptance: NW backend not found at $NW_ROOT" >&2
  exit 1
fi

export ENABLE_DEV_LOGIN=true
export ENFORCE_ACCOUNT_LICENSE=false
export NODE_ENV=test
export NOTIFICATION_PROVIDER=console
export MSG91_AUTH_KEY="${MSG91_AUTH_KEY:-test-msg91-key}"

echo "integration-acceptance: BB isolation tests (inject)..."
(
  cd "$ROOT"
  export DATABASE_URL="$BB_DATABASE_URL"
  export INTEGRATION_SECRET_ENCRYPTION_KEY
  export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
  bun test tests/integration/nazdikwala-integration-auth.integration.test.ts
)

if [[ -d "$NW_ROOT" ]]; then
  echo "integration-acceptance: NW unit/platform tests..."
  (
    cd "$NW_ROOT"
    export DATABASE_URL="$NAZDIKWALA_DATABASE_URL"
    export INTEGRATION_SECRET_ENCRYPTION_KEY
    export BILLING_BABA_INTEGRATION_PLATFORM_SECRET
    export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
    bun test tests/billing-baba-platform-auth.test.ts tests/billing-baba-integration-idempotency.test.ts
  )
fi

echo "integration-acceptance: reseed platform secrets for live HTTP..."
seed_platform_secrets

issue_tokens

if [[ -f "$ROOT/.env" ]]; then
  BB_ENV_BACKUP="$RUN_DIR/bb-env.bak"
  mv "$ROOT/.env" "$BB_ENV_BACKUP"
fi

ensure_port_free "$BB_PORT"
ensure_port_free "$NW_PORT"

echo "integration-acceptance: starting APIs..."
(
  cd "$ROOT"
  export DATABASE_URL="$BB_DATABASE_URL"
  export HOST=127.0.0.1
  export PORT="$BB_PORT"
  export INTEGRATION_SECRET_ENCRYPTION_KEY
  export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
  export JWT_SECRET JWT_REFRESH_SECRET
  bun src/server.ts >"$RUN_DIR/bb.log" 2>&1 &
  echo "bb $!" >>"$PID_FILE"
)
(
  cd "$NW_ROOT"
  export DATABASE_URL="$NAZDIKWALA_DATABASE_URL"
  export HOST=127.0.0.1
  export PORT="$NW_PORT"
  export BILLING_BABA_API_BASE_URL="$BB_E2E_URL"
  export BILLING_BABA_INTEGRATION_PLATFORM_SECRET
  export NAZDIKWALA_INTEGRATION_PLATFORM_SECRET
  export INTEGRATION_SECRET_ENCRYPTION_KEY
  export JWT_SECRET="${JWT_SECRET:-acceptance-jwt-secret-min-32-chars-long}"
  bun src/server.ts >"$RUN_DIR/nw.log" 2>&1 &
  echo "nw $!" >>"$PID_FILE"
)

wait_health "http://127.0.0.1:${BB_PORT}/health"
wait_health "http://127.0.0.1:${NW_PORT}/health"

echo "integration-acceptance: bilateral HTTP tests..."
(
  cd "$ROOT"
  export DATABASE_URL="$BB_DATABASE_URL"
  bun test tests/integration/nazdikwala-bilateral.acceptance.test.ts
)
(
  cd "$NW_ROOT"
  export DATABASE_URL="$NAZDIKWALA_DATABASE_URL"
  export BILLING_BABA_E2E_URL="$BB_E2E_URL"
  export NAZDIKWALA_E2E_URL
  export NAZDIKWALA_E2E_VENDOR_JWT
  export BB_E2E_OWNER_TOKEN
  export BB_E2E_BUSINESS_ID
  bun test tests/billing-baba-bilateral.acceptance.test.ts
)

if command -v python3 >/dev/null 2>&1; then
  echo "integration-acceptance: endpoint matrix (incl. disconnect/reconnect)..."
  python3 "$SCRIPT_DIR/verify-integration-endpoints.py"
fi

bb_id="$(psql "$DATABASE_URL" -tAc "SELECT integration_id FROM business_integrations WHERE provider='nazdikwala' AND status='connected' LIMIT 1;" 2>/dev/null | tr -d '[:space:]' || true)"
nw_id="$(psql "$NAZDIKWALA_DATABASE_URL" -tAc "SELECT integration_id FROM vendor_integrations WHERE provider='BILLING_BABA' AND status='CONNECTED' LIMIT 1;" 2>/dev/null | tr -d '[:space:]' || true)"
if [[ -n "$bb_id" && -n "$nw_id" && "$bb_id" != "$nw_id" ]]; then
  echo "integration-acceptance: integration_id mismatch bb=$bb_id nw=$nw_id" >&2
  exit 1
fi
if [[ -n "$bb_id" ]]; then
  echo "integration-acceptance: shared integration_id=$bb_id"
fi

bb_cred="$(psql "$DATABASE_URL" -tAc "SELECT COUNT(*) FROM integration_partner_credentials WHERE status='active';" 2>/dev/null | tr -d '[:space:]' || echo 0)"
nw_cred="$(psql "$NAZDIKWALA_DATABASE_URL" -tAc "SELECT COUNT(*) FROM integration_partner_credentials WHERE status='active';" 2>/dev/null | tr -d '[:space:]' || echo 0)"
echo "integration-acceptance: active partner credentials bb=$bb_cred nw=$nw_cred"

echo "integration-acceptance: OK"
