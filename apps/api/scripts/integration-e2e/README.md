# Billing Baba × Nazdikwala — integration E2E harness

## Prerequisites

- Two PostgreSQL databases (Billing Baba API + Nazdikwala backend), migrated.
- Paired platform secrets:
  - `NAZDIKWALA_INTEGRATION_PLATFORM_SECRET` on Billing Baba
  - Same value stored as Nazdikwala outbound platform secret (or env bootstrap + DB row)
  - `BILLING_BABA_INTEGRATION_PLATFORM_SECRET` on Nazdikwala (verify BB→NW ping)
- Per-app `INTEGRATION_SECRET_ENCRYPTION_KEY` (32-byte base64).
- `BILLING_BABA_API_BASE_URL` on Nazdikwala pointing at Billing Baba API.
- Seeded Billing Baba owner user + business; Nazdikwala vendor owner JWT for bilateral UI-less tests.

After pairing in a full E2E run, verify:

- `GET $BILLING_BABA_E2E_URL/integrations/nazdikwala/catalog/items` (Partner-HMAC) returns `200`
- `POST $BILLING_BABA_E2E_URL/webhooks/nazdikwala/orders` accepts NW outbox payloads
- Billing Baba Flutter **Marketplace orders** can accept/reject/finalize and NW sees status webhooks

## Local acceptance

```bash
export REQUIRE_INTEGRATION_ACCEPTANCE=1
export DATABASE_URL=postgres://...        # BB test DB
export NAZDIKWALA_DATABASE_URL=postgres://...
export BILLING_BABA_E2E_URL=http://127.0.0.1:3001/api/v1
export NAZDIKWALA_E2E_URL=http://127.0.0.1:3000/v1
# ... integration secrets as above

./apps/api/scripts/integration-e2e/run-integration-acceptance.sh
```

Ordinary `bun test` without `REQUIRE_INTEGRATION_ACCEPTANCE` may skip bilateral files via `describe.skipIf`.

## CI

Workflow `integration-acceptance` sets `REQUIRE_INTEGRATION_ACCEPTANCE=1` and fails if required env is missing or tests are skipped.
