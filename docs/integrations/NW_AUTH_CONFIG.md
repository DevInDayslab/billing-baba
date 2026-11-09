# Nazdikwala — Billing Baba integration configuration

Mirrors [BB_AUTH_IMPLEMENTATION.md](./BB_AUTH_IMPLEMENTATION.md) with **Nazdikwala-specific** env names (`backend/`).

## Required environment (when integration is enabled)

| Variable | Purpose |
|----------|---------|
| `INTEGRATION_SECRET_ENCRYPTION_KEY` | Base64 of exactly 32 bytes; encrypts platform + partner secrets at rest (independent from Billing Baba’s key) |
| `BILLING_BABA_INTEGRATION_PLATFORM_SECRET` | Bootstrap for verifying **Billing Baba → Nazdikwala** Platform-HMAC |

Outbound **Nazdikwala → Billing Baba** signing secrets are **not** environment variables. They live encrypted in `integration_platform_secrets` (`direction=outbound`, `counterpart=billing_baba`) and must match Billing Baba’s `NAZDIKWALA_INTEGRATION_PLATFORM_SECRET`.

## Operational defaults (not configurable via env)

Challenge TTL 15m, auth code 120s, max attempts 5, platform/partner rotation overlap 24h, authorize rate limits 10/challenge and 30/IP — see `backend/src/config/integration.config.ts`.

## Platform secret rotation

| Direction | Stored as | Rotate (admin JWT) |
|-----------|-----------|-------------------|
| Inbound (verify BB → NW) | `integration_platform_secrets` inbound / billing_baba | `POST /v1/integrations/billing-baba/platform-secret/inbound/rotate` |
| Outbound (sign NW → BB) | `integration_platform_secrets` outbound / billing_baba | `POST /v1/integrations/billing-baba/platform-secret/outbound/rotate` |

- No `*_PREVIOUS`, `INBOUND`, or `OUTBOUND` environment variables.
- Overlap is enforced in the database; revoked rows are not accepted after grace.
- Rotation responses return `platform_secret` **once**; operators must provision the counterpart application (Billing Baba env or Nazdikwala outbound DB row).

## Inbound verification

Platform-HMAC middleware: `createPlatformHmacPreHandler()` — probe: `POST /v1/integrations/billing-baba/platform/ping`.

## Signing outbound requests

`signBillingBabaPlatformRequest()` in `backend/src/integrations/billing-baba-platform-client.ts` reads the active outbound DB secret.
