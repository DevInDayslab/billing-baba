# Billing Baba — Nazdikwala authentication implementation

```yaml
integration_contract_version: "2026-11-09.5.2"
scope: authentication_only
```

This document describes **implemented** server behavior in `apps/api` for Nazdikwala linking and Partner-HMAC. Sync, catalog, and orders are out of scope.

## Environment variables (mandatory only)

| Variable | Required | Purpose |
|----------|----------|---------|
| `INTEGRATION_SECRET_ENCRYPTION_KEY` | Yes | Base64 of 32 bytes; AES-256-GCM for partner + platform secrets at rest |
| `INTEGRATION_PLATFORM_SECRET` | Yes | Bilateral Platform-HMAC (verify + sign); same value on Nazdikwala |
| `NAZDIKWALA_API_BASE_URL` | Optional | Counterpart API root for future BB → NW Platform calls |

Operational tuning lives in [`integration.config.ts`](../../apps/api/src/config/integration.config.ts) (not environment).

### Counterpart provisioning (bilateral)

| Application | Platform-HMAC secret | API base |
|-------------|---------------------|----------|
| Billing Baba | `INTEGRATION_PLATFORM_SECRET` | `NAZDIKWALA_API_BASE_URL` (optional) |
| Nazdikwala | `INTEGRATION_PLATFORM_SECRET` (identical) | `BILLING_BABA_API_BASE_URL` |

Each app has its own `INTEGRATION_SECRET_ENCRYPTION_KEY`. `integration_platform_secrets` DB rows optional for rotation grace only. See `ENV_MIGRATION.md`.

## Platform secret rotation (DB-backed)

- Encrypted rows in `integration_platform_secrets` (`direction=inbound`, `counterpart=nazdikwala`).
- No `*_PREVIOUS` environment variables.
- Rotate: `POST /api/v1/integrations/nazdikwala/platform-secret/rotate` — returns new `platform_secret` once; old secret valid during 24h overlap, then auto-revoked.
- Provision the new value on Nazdikwala as the encrypted **outbound** row (`direction=outbound`, `counterpart=billing_baba`) via `POST /v1/integrations/billing-baba/platform-secret/outbound/rotate` or ops seeding — must match this Billing Baba env/bootstrap value for Nazdikwala → Billing Baba calls.

## HMAC canonicalization (v1)

```text
signed_payload = {unix_seconds}.{raw_utf8_body}
signature = hex(HMAC_SHA256(secret, signed_payload))
```

### Headers

| Header | Platform-HMAC | Partner-HMAC |
|--------|---------------|--------------|
| `X-Integration-Timestamp` | Required | Required |
| `X-Integration-Signature` | Required | Required |
| `X-Integration-Integration-Id` | — | Required |
| `X-Integration-Nonce` | — | Required (UUID) |

Replay window: ±300 seconds on timestamp. Partner requests require a unique nonce per `integration_id`.

Alias: `X-Nazdikwala-Signature` may be sent instead of `X-Integration-Signature`.

## Endpoints (prefix `/api/v1/integrations`)

| ID | Method | Path | Auth |
|----|--------|------|------|
| BB-INT-001 | POST | `/nazdikwala/link/initiate` | JWT + business + owner/manager |
| BB-INT-001b | POST | `/nazdikwala/link/authorize` | Platform-HMAC |
| BB-INT-002 | POST | `/nazdikwala/link/complete` | Platform-HMAC |
| BB-INT-003 | GET | `/nazdikwala/status` | JWT + business |
| BB-INT-011 | POST | `/nazdikwala/disconnect` | JWT + owner/manager |
| BB-INT-012 | POST | `/nazdikwala/credentials/rotate` | JWT + owner/manager |
| SYNC-070 | POST | `/nazdikwala/reconnect` | JWT + owner/manager |
| (probe) | POST | `/nazdikwala/partner/ping` | Partner-HMAC |

## Credential lifecycle

- `partner_secret` is returned **once** on successful `link/complete` or `reconnect`, and on `credentials/rotate`.
- Idempotent `link/complete` replay returns summary only (`partner_credentials_issued: true`); **never** re-emits the secret.
- Lost secret: use `credentials/rotate` or `reconnect` after `disconnect`.
- Disconnect revokes all credentials immediately and invalidates pending authorization codes.

## Error codes (representative)

| Code | HTTP | retryable |
|------|------|-----------|
| `CHALLENGE_LOCKED` | 409 | false |
| `CHALLENGE_INVALID` | 401 | false |
| `AUTHORIZATION_CODE_INVALID` | 403 | false |
| `INTEGRATION_SIGNATURE_INVALID` | 401 | false |
| `INTEGRATION_NONCE_REPLAY` | 409 | false |
| `INTEGRATION_DISCONNECTED` | 403 | false |
| `INTEGRATION_RATE_LIMITED` | 429 | true |

## Audit events

Stored in `integration_audit_events` (no secrets or plaintext codes): `integration.link.initiated`, `integration.link.authorized`, `integration.link.completed`, `integration.disconnected`, `integration.reconnected`, `integration.credentials.rotated`, `integration.challenge.locked`.

## Database

Migration: `0076_nazdikwala_integration_auth.sql`

Tables: `business_integrations`, `integration_link_challenges`, `integration_authorization_codes`, `integration_partner_credentials`, `integration_request_nonces`, `integration_idempotency_keys`, `integration_audit_events`.
