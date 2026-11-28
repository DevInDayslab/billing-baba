# Integration environment migration (2026-11-10)

## Target shape

### Billing Baba (`apps/api/.env`)

```env
INTEGRATION_SECRET_ENCRYPTION_KEY=   # 32-byte base64, BB-only
INTEGRATION_PLATFORM_SECRET=         # shared with Nazdikwala
NAZDIKWALA_API_BASE_URL=             # optional, e.g. https://…/v1
```

### Nazdikwala (`backend/.env`)

```env
INTEGRATION_SECRET_ENCRYPTION_KEY=   # 32-byte base64, NW-only
INTEGRATION_PLATFORM_SECRET=         # same value as Billing Baba
BILLING_BABA_API_BASE_URL=           # e.g. https://…/api/v1
```

## Mapping (old → new)

| Old (BB) | New (BB) |
|----------|----------|
| `NAZDIKWALA_INTEGRATION_PLATFORM_SECRET` | `INTEGRATION_PLATFORM_SECRET` (same value) |

| Old (NW) | New (NW) |
|----------|----------|
| `BILLING_BABA_INTEGRATION_PLATFORM_SECRET` | `INTEGRATION_PLATFORM_SECRET` |
| `NAZDIKWALA_INTEGRATION_PLATFORM_SECRET` | remove (was duplicate outbound seed) |
| `BILLING_BABA_OUTBOUND_PLATFORM_SECRET` | **removed** |

## Behavior changes

- **Platform-HMAC signing** uses `INTEGRATION_PLATFORM_SECRET` from env on both apps (no outbound DB row required).
- **Platform-HMAC verification** accepts configured env secret **plus** active/rotating rows in `integration_platform_secrets` (rotation grace preserved).
- **Partner-HMAC** (`partner_secret` at link complete) is unchanged — not env-based.
- Legacy env names are still accepted at load time; remove them from Railway after cutover.

## Production migration (Railway)

1. Pick one platform secret value (today: use existing `NAZDIKWALA_INTEGRATION_PLATFORM_SECRET` on BB).
2. Set `INTEGRATION_PLATFORM_SECRET` to that value on **both** BB API and NW backend.
3. Keep each app’s existing `INTEGRATION_SECRET_ENCRYPTION_KEY` — **do not** share encryption keys.
4. On NW: set `BILLING_BABA_API_BASE_URL` if not already set.
5. On BB: optionally set `NAZDIKWALA_API_BASE_URL`.
6. Remove `BILLING_BABA_OUTBOUND_PLATFORM_SECRET` from NW if present.
7. After deploy, remove deprecated platform env aliases when convenient.
8. **Do not** delete `integration_platform_secrets` rows; they remain for rotation overlap until revoked by time.

## Local sync

```bash
cd apps/api && bun run env:sync-integration-railway
cd backend && bun run env:sync-integration-railway   # nazdikwala repo
```
