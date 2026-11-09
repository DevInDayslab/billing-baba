# Contract amendment v2026-11-09.5.3 — Pairing UX

**Status:** Implemented in code (both repos); treat as production-ready only after bilateral acceptance + migration `0078` on BB Postgres.

**Scope:** Mobile/desktop pairing only. Order sync, Partner-HMAC, and Platform-HMAC semantics unchanged.

## Pairing lifecycle (normative)

1. **Initiate** (BB JWT): issue challenge + six-digit code; render QR + code on desktop.
2. **Preview** (non-consuming): validate challenge; return Billing Baba business display name only. **Does not** authorize, consume, or connect.
3. **Confirm** (client UX): vendor owner explicitly approves after preview.
4. **Complete** (NW JWT → BB authorize + complete): re-validate code, expiry, attempts, and vendor ownership; consume challenge; establish integration.

A successful preview **must not** imply a later successful complete.

## QR payload (v5.3)

Structured token — **no** `?code=` query on new challenges (avoids URI/query logging of secrets):

```text
billingbaba://pairing/v1/{base64url(JSON)}
```

JSON: `{ "v": 1, "c": "<link_challenge_id>", "p": "<6-digit code>" }`

Scanners decode locally; legacy `billingbaba://integration-link/{uuid}?code=` may still be parsed by NW mobile for in-flight challenges only.

**Logging:** Applications, HTTP access logs, analytics, and error reports must **not** record `challenge_code`, decoded QR payloads, or authorization codes.

## API changes

### BB-INT-001c · `POST /api/v1/integrations/nazdikwala/link/preview` — **IMPLEMENTED** (requires v5.3)

**Auth:** Platform-HMAC (Nazdikwala → Billing Baba only)

**Request:** `{ schema_version: 1, link_challenge_id?, challenge_code? }` (at least one required)

**Behaviour:**

- Non-consuming validation; returns `business_display_name`, `link_challenge_id`, `billing_baba_business_id`, `expires_at`.
- Code-only resolve: unique **active** row via `code_lookup_hash`; `matches.length !== 1` → generic invalid (no enumeration).
- Rate limits: per IP + per code lookup hash (preview); per challenge + IP when `link_challenge_id` present.
- Wrong code with known challenge: increment attempts; lock at `max_attempts` (preview **and** complete paths).

### NW-INT-003a · `POST /v1/vendors/me/integrations/billing-baba/link/preview` — **IMPLEMENTED** (requires v5.3)

**Auth:** Vendor JWT; vendor owner

Proxies to BB-INT-001c. Additional per-vendor and per-IP rate limits on NW before outbound call. Response must not echo `challenge_code`.

### BB-INT-001 `qr_payload`

Returns v5.3 structured token (see above). `challenge_code` remains in initiate JSON for desktop display only.

### Database (Billing Baba)

`integration_link_challenges.code_lookup_hash` (indexed) — migration `0078_integration_link_challenge_code_lookup.sql`.

Mirrored in `nazdikwala/docs/integrations/AMENDMENT_v5.3_pairing_ux.md`.
