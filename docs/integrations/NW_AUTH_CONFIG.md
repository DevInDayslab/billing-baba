# Nazdikwala — Billing Baba integration configuration

Mirror env semantics: `ENV_MIGRATION.md` and `BB_AUTH_IMPLEMENTATION.md`.

## Required (when integration enabled)

| Variable | Purpose |
|----------|---------|
| `INTEGRATION_SECRET_ENCRYPTION_KEY` | Base64 of 32 bytes; encrypts partner + platform rows at rest (NW-only) |
| `INTEGRATION_PLATFORM_SECRET` | Bilateral Platform-HMAC — **same value as Billing Baba** |
| `BILLING_BABA_API_BASE_URL` | e.g. `https://…/api/v1` |

Signing and verification use `INTEGRATION_PLATFORM_SECRET`. DB `integration_platform_secrets` rows remain for rotation overlap only.
