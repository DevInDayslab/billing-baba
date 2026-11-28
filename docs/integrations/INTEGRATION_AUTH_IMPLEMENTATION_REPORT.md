# Integration auth implementation report (Phase 9)

**Date:** 2026-11-09  
**Contract:** `2026-11-09.5.2`  
**Production readiness:** Not claimed until `integration-acceptance` workflow passes with live env.

## Summary

- **Billing Baba:** Hardened `link/authorize`, `credentials/rotate`, and `reconnect` idempotency; expanded integration tests.
- **Nazdikwala:** Migration `0032_billing_baba_integration_auth`, integration persistence, Platform-HMAC client to BB, NW-INT-003 orchestration with transaction-safe completion, Partner-HMAC `partner/ping`, JWT disconnect/rotate/reconnect (local only).
- **Bilateral:** Acceptance harness + `REQUIRE_INTEGRATION_ACCEPTANCE=1` gate; workflow `integration-acceptance.yml`.
- **v5.3 peer lifecycle:** Deferred — see [AMENDMENT_v5.3_peer_lifecycle.md](./AMENDMENT_v5.3_peer_lifecycle.md).

## Nazdikwala files (primary)

| Area | Path |
|------|------|
| Migration | `nazdikwala/backend/drizzle/0032_billing_baba_integration_auth.sql` |
| Schema | `backend/src/db/schema/integration-billing-baba.ts`, `platform.ts` |
| Service | `backend/src/integrations/billing-baba-integration.service.ts` |
| HTTP client | `backend/src/integrations/billing-baba-api-client.ts` |
| Partner HMAC | `backend/src/integrations/partner-hmac.middleware.ts` |
| Routes | `backend/src/routes/v1.routes.ts`, `billing-baba-integration.routes.ts` |

## Billing Baba files (hardening)

| Area | Path |
|------|------|
| Idempotency | `apps/api/src/modules/integrations/nazdikwala/nazdikwala-integration.service.ts` |
| Tests | `apps/api/tests/integration/nazdikwala-integration-auth.integration.test.ts` |
| Acceptance | `apps/api/tests/integration/nazdikwala-bilateral.acceptance.test.ts` |
| Harness | `apps/api/scripts/integration-e2e/` |

## Endpoints

| ID | Side | Status |
|----|------|--------|
| NW-INT-001/002 | NW | Implemented (connect/status) |
| NW-INT-003 | NW | Implemented |
| NW-INT-011/012, SYNC-070 | NW | JWT local lifecycle |
| BB-INT-001–003, 011, 012, SYNC-070 | BB | Implemented |
| Partner ping | Both | Implemented |

## Tests

- **BB isolation:** `bun test tests/integration/nazdikwala-integration-auth.integration.test.ts` (requires BB `DATABASE_URL`).
- **Acceptance:** `REQUIRE_INTEGRATION_ACCEPTANCE=1` + `./scripts/integration-e2e/run-integration-acceptance.sh`.
- **NW unit:** `backend/tests/billing-baba-integration-idempotency.test.ts`, `integration-crypto.test.ts`.

## Known limitations

- Disconnect/reconnect on one side does not sync the peer (until v5.3 approval).
- NW `reconnect` / `rotate` update Nazdikwala credentials only; Billing Baba Partner-HMAC secrets may diverge unless BB JWT lifecycle is used on BB.

## UI

No Flutter or vendor-web integration UI changes in this workstream.
