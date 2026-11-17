# AI investigation brief: Nazdikwala catalog import fails — Billing Baba `GET /catalog/items` returns 500

**Priority:** P0 — blocks catalog sync and “import from Billing Baba” in the Gloxal (Nazdikwala) vendor app after link/resync.  
**Reporter:** Nazdikwala integration workstream (cross-repo).  
**Billing Baba branch with fix (verify + deploy):** `feature/integration-testing`  
**Likely commit message:** `refactor(integration): streamline raw body handling and enhance secret decryption`

---

## 1. Symptom (production)

| Layer | What the user sees |
|--------|---------------------|
| **Gloxal Vendor app** | Integrations → Billing Baba → **Resync** shows snackbar: *“Billing Baba catalog API failed (often a GET body handling bug on an older Billing Baba deploy). Update Billing Baba production and retry.”* |
| **Earlier (before Nazdikwala mapped the error)** | Generic text **“An unexpected error occurred”** — that string is **Billing Baba’s** masked 500 message (see `apps/api/src/middleware/error.middleware.ts`). |
| **Integration UI** | Link shows **Linked & Active**; sync status **Needs attention**; item count stays low (e.g. 3 manual NW products) because import-candidates never loads BB catalog. |

Pairing, status, and many platform calls can still work; **partner HMAC GET catalog list** is the failing step.

---

## 2. End-to-end call chain (who calls whom)

```
Gloxal Vendor App (Flutter)
  POST /v1/vendors/me/integrations/billing-baba/resync
  GET  /v1/vendors/me/integrations/billing-baba/catalog/import-candidates?limit=100
        ↓
Nazdikwala Fastify API (Railway production)
  Uses stored partner secret + integration_id
  GET {BILLING_BABA_API_BASE_URL}/integrations/nazdikwala/catalog/items?limit=100
  Headers: X-Integration-Timestamp, X-Integration-Signature, X-Integration-Nonce,
            X-Integration-Integration-Id
  Body: (none) — HMAC signed over empty UTF-8 body `""`
        ↓
Billing Baba API  ← **500 INTERNAL_SERVER_ERROR here in production**
  Route: GET /api/v1/integrations/nazdikwala/catalog/items
  preHandler: partnerHmac → controller.listCatalogItems → listNazdikwalaCatalogItems
```

Nazdikwala client reference (sibling repo): `backend/src/clients/billing-baba-catalog.client.ts` → `billingBabaListCatalogItems` / `fetchAllBbCatalogItems`.

Gloxal vendor app points at Nazdikwala prod: `https://backend-production-55e64.up.railway.app`.

---

## 3. Root cause (Billing Baba)

### 3.1 Primary: `preParsing` hook crashes on GET when `payload` is null/undefined

**File:** `apps/api/src/modules/integrations/nazdikwala/nazdikwala-integration.routes.ts`

Paths in `captureRawBodyPaths` include:

- `/nazdikwala/catalog/items`
- `/nazdikwala/availability`
- … (POST platform routes)

For **GET** requests, Fastify’s `preParsing` hook often receives **`payload === null` or `undefined`** (no body). **Before the fix**, the hook did:

```typescript
} else {
  const chunks: Buffer[] = [];
  for await (const chunk of payload as AsyncIterable<Buffer>) {
    // ...
  }
}
```

Iterating `null`/`undefined` throws an **unhandled TypeError** → global error handler → **HTTP 500** with message **`An unexpected error occurred`** (`error.middleware.ts` lines 56–58).

Partner HMAC for GET expects **`rawBody === ''`** (empty string). Nazdikwala signs `signPartnerPayload(secret, "")`. After fix, `request.rawBody` must be `Buffer.alloc(0)` so `rawBody.toString('utf8')` is `''` in `partner-hmac.middleware.ts`.

### 3.2 Why `app.inject` tests may have missed this

`tests/integration/nazdikwala-catalog.integration.test.ts` uses `app.inject({ method: 'GET', ... })`, which can pass a payload shape **different from real HTTP** through Railway/proxy. Production traffic from `fetch()` triggers the null-payload path.

### 3.3 Secondary hardening (same branch)

**File:** `apps/api/src/modules/integrations/nazdikwala/nazdikwala-integration.service.ts`

`loadPartnerSecrets` / `loadSignOutboundSecrets` previously did `rows.map(decryptPartnerSecret)` — a **single bad ciphertext** (wrong encryption key after rotation) could throw and also produce **500**. Refactored to `decryptCredentialSecrets()` with per-row try/catch (mirrors Nazdikwala pattern).

---

## 4. Fix already implemented on branch (verify before deploy)

### 4.1 New helper

**File:** `apps/api/src/modules/integrations/shared/integration-raw-body.ts`

```typescript
export async function captureIntegrationRawBody(payload: unknown): Promise<Buffer> {
  if (payload == null) {
    return Buffer.alloc(0);  // critical for GET partner routes
  }
  // buffer | string | stream ...
}
```

### 4.2 Wired into routes

- `nazdikwala-integration.routes.ts` — `preParsing` uses `await captureIntegrationRawBody(payload)`
- `nazdikwala-webhooks.routes.ts` — same pattern (POST-only today, but consistent)

### 4.4 Unit test

**File:** `apps/api/tests/unit/integration-raw-body.test.ts`

- Asserts `null` / `undefined` → empty buffer.

### 4.5 Integration test (existing)

**File:** `apps/api/tests/integration/nazdikwala-catalog.integration.test.ts`

- `GET catalog/items with partner HMAC returns paginated items` — should pass when DB tests enabled.

---

## 5. What the AI agent in this repo should do

### Step A — Confirm fix is present on the deploy branch

1. Read `integration-raw-body.ts` and `nazdikwala-integration.routes.ts` — must **not** iterate `payload` without null check.
2. Confirm `nazdikwala-integration.service.ts` uses safe secret decryption helper.
3. `git log` on `feature/integration-testing` (or production branch) contains the raw-body fix.

### Step B — Run tests locally

From `apps/api`:

```bash
bun test tests/unit/integration-raw-body.test.ts
# If DATABASE_URL + integration test env configured:
bun test tests/integration/nazdikwala-catalog.integration.test.ts
```

### Step C — Manual smoke (optional, needs real integration)

Partner GET with empty body (pseudo):

1. Obtain `integration_id` + partner secret for a **connected** link.
2. Sign `timestamp + "." + ""` with HMAC-SHA256 (hex), same headers as Nazdikwala.
3. `GET {API_PREFIX}/integrations/nazdikwala/catalog/items?limit=10`
4. Expect **200** and JSON `{ data: [...], next_cursor: string | null }` — **not** 500.

Test helpers: `tests/helpers/integration-hmac.ts` → `signPartnerRequest`.

### Step D — Deploy Billing Baba API to Railway production

Until production runs the fixed build, **Nazdikwala cannot list import candidates** for any linked vendor.

After deploy:

- Nazdikwala vendor app → Integrations → Resync → import dialog or “catalog up to date”.
- No snackbar about catalog API failure.

### Step E — Regression check on related GET partner routes

Also listed in `captureRawBodyPaths`:

- `/nazdikwala/availability` (GET + partner HMAC)

Same null-payload bug would apply pre-fix.

---

## 6. Out of scope / not the issue

| Item | Notes |
|------|--------|
| Nazdikwala pairing secrets | Link is **connected**; failure is on catalog GET after auth. |
| Flutter vendor app | Only displays API message; no “unexpected error” string in app source. |
| Catalog DB query `listNazdikwalaCatalogItems` | Unlikely primary cause; failure occurs **before** controller if `preParsing` throws. Still verify DB if 500 persists **after** raw-body deploy. |
| `BILLING_BABA_API_BASE_URL` on Nazdikwala | Must include `/api/v1`; wrong URL usually yields 404/unreachable, not this specific 500. |

---

## 7. Acceptance criteria

- [ ] Production Billing Baba: `GET /api/v1/integrations/nazdikwala/catalog/items` with valid partner HMAC and **empty body** returns **200** (or 401/403 with clear integration error codes, never unhandled 500).
- [ ] Gloxal vendor **Resync** opens import flow when BB has unmapped items.
- [ ] Error middleware no longer emits `An unexpected error occurred` for this path under normal connected integration.
- [ ] Unit test `integration-raw-body.test.ts` passes in CI.

---

## 8. Key file index (Billing Baba `apps/api`)

| Path | Role |
|------|------|
| `src/middleware/error.middleware.ts` | Masks 500 as `"An unexpected error occurred"` |
| `src/modules/integrations/nazdikwala/nazdikwala-integration.routes.ts` | `preParsing` + route registration |
| `src/modules/integrations/shared/integration-raw-body.ts` | **Fix:** null-safe raw body capture |
| `src/modules/integrations/shared/partner-hmac.middleware.ts` | Verifies HMAC over `rawBody` string |
| `src/modules/integrations/nazdikwala/nazdikwala-integration.controller.ts` | `listCatalogItems` |
| `src/modules/integrations/nazdikwala/nazdikwala-catalog.service.ts` | DB pagination for catalog DTOs |
| `src/modules/integrations/nazdikwala/nazdikwala-integration.service.ts` | `verifyPartnerRequest`, `loadPartnerSecrets` |
| `tests/integration/nazdikwala-catalog.integration.test.ts` | GET catalog integration test |
| `tests/unit/integration-raw-body.test.ts` | Null payload unit test |

---

## 9. Paste-this prompt for Cursor / agent in Billing Baba repo

```
Read docs/integrations/NAZDIKWALA_CATALOG_GET_500_AI_BRIEF.md.

Verify the GET /integrations/nazdikwala/catalog/items preParsing fix is on the branch that Railway production deploys. Run apps/api unit test integration-raw-body.test.ts and nazdikwala-catalog integration test if DB is available.

If fix is missing on production branch, cherry-pick or merge from feature/integration-testing, then deploy API to Railway.

If 500 persists after deploy, capture request logs for that path (preParsing vs partnerHmac vs listNazdikwalaCatalogItems) and fix the remaining throw — do not only improve error messages.
```

---

## 10. Contact / contract docs

Internal BB docs: `docs/integrations/API_CONTRACTS.md` (catalog items for Nazdikwala peer).  
Nazdikwala mirrors partner catalog pull in integration analysis (sibling repo `docs/BILLING_BABA_NAZDIKWALA_INTEGRATION_ANALYSIS.md`).