---
name: Integration docs pack
overview: Pre-write contract consistency review against both codebases, then create mirrored docs/integrations packs (README, DATA_MODELS, API_CONTRACTS) on feat/bb-nw-integration — security-first linking, frozen contract_version, no redundant idempotency — docs only, no app code.
todos:
  - id: git-branches
    content: "In billing-baba and nazdikwala: checkout develop, create/checkout feat/bb-nw-integration"
    status: completed
  - id: contract-consistency-review
    content: "Read-only review of both repos: implemented vs proposed, enum/field conflicts, lifecycle gaps, security/idempotency gaps, list TBDs — output review notes before任何 doc write"
    status: completed
  - id: freeze-contract-version
    content: Define integration contract_version (e.g. 2026-03-29.1) and shared canonical schemas (order_payload v1, signing v1) used in all six files
    status: completed
  - id: write-api-nw
    content: Write nazdikwala API_CONTRACTS.md per hardened requirements (mandatory envelope fields, signing spec, health endpoints)
    status: completed
  - id: write-api-bb
    content: Write billing-baba API_CONTRACTS.md; byte-level cross-validate with nazdikwala
    status: completed
  - id: write-models-both
    content: Write DATA_MODELS.md both repos — idempotency responsibility table, link challenge tables, integration_id columns, mapping lifecycle
    status: completed
  - id: write-readme-both
    content: Write README.md — Contract Freeze Gate, phases, checklist with contract IDs, mock fixtures (not 501)
    status: completed
  - id: validate-docs
    content: Post-write validation vs repos + contract_version parity across duplicate docs
    status: completed
isProject: false
---

# Billing Baba × NazdikWala integration documentation (revised)

## Critical execution order

**Do not generate the six files from the outline alone.**

1. **Contract consistency review** (read-only grep/read of both repos) → short internal review artifact in chat (not a seventh repo file).
2. Resolve or explicitly mark **TBD** anything the review flags — **no silent defaults** for price ownership, auto-invoice, godown policy, variant mapping.
3. Fix **`contract_version`** and canonical schemas.
4. Write the **six files** on `feat/bb-nw-integration`.
5. **Validate** docs against code + cross-repo parity.

```mermaid
flowchart TD
  review[ContractConsistencyReview]
  freeze[ContractVersionAndSchemas]
  write[SixFiles]
  validate[CrossRepoValidation]
  review --> freeze
  freeze --> write
  write --> validate
```

Review must detect:

1. Existing implementation vs proposed design mismatches (e.g. NW stub `connect`, BB `online_orders` table without routes).
2. Conflicting enums, field names, payloads (NW minor units vs BB `NUMERIC(18,4)` strings; `external_store_id` vs `business_id`).
3. Missing lifecycle transitions (cancel before/after invoice, finalize failure, callback failure).
4. Security and idempotency gaps.
5. Decisions that must remain **TBD**.

---

## Git branches (both repositories)

| Repository | Base | Branch |
|------------|------|--------|
| billing-baba | `develop` | `feat/bb-nw-integration` |
| nazdikwala | `develop` | `feat/bb-nw-integration` |

Docs only on this branch. No commit/push unless user asks.

---

## Deliverables (unchanged: exactly six files)

| Repository | `docs/integrations/README.md`, `DATA_MODELS.md`, `API_CONTRACTS.md` |

Each file header includes:

```text
integration_contract_version: "YYYY-MM-DD.N"
```

Both repos must carry the **same** `integration_contract_version` and matching endpoint IDs / JSON schemas.

---

## 1. Business linking and security (document in README + API_CONTRACTS + DATA_MODELS)

**`integration_id` is an identifier, not an authentication credential.**

Document a **challenge-based mutual link** (all **PROPOSED** unless code exists):

| Step | Actor | Requirement |
|------|-------|----------------|
| Initiate | BB owner (JWT) | `POST .../link/initiate` → `link_challenge_id`, short code, `expires_at` (e.g. 15 min), bound to `business_id` |
| Present | NW vendor owner (JWT) | Vendor enters code or scans BB-issued payload; `POST .../link/complete` on NW + BB |
| Confirm | Both | Mutual confirmation: BB records `vendor_id`, NW records `business_id`; issue shared `integration_id` |
| Auth | Partner APIs | Separate **integration credentials** (signed requests or opaque partner token); rotation + revocation endpoints |
| Phone | Discovery only | Optional phone lookup **TBD** — never sole permanent bind |

**Security requirements to document explicitly:**

- One-time challenge with expiry; challenge consumed on success (replay prevented).
- Verify authenticated BB user is **owner/manager** of `business_id`; NW user is **vendor owner** of `vendor_id`.
- No linking without both sides’ authenticated approval.
- Credential rotation (`POST .../credentials/rotate`) and disconnect (`POST .../disconnect`) revoke partner auth; `integration_id` may remain for audit.
- Partner request authentication: document **canonical HMAC** (see Webhooks below) or mTLS/OAuth — mark chosen scheme **TBD** if not decided at freeze.

**Proposed schema additions:**

- BB: `integration_link_challenges` (challenge_id, business_id, code_hash, expires_at, consumed_at).
- NW: same or mirror in `vendor_integrations` flow tables — keep minimal.

**NW schema correction:** add **`integration_id` dedicated column** on `vendor_integrations` (PROPOSED migration); do not rely on `config` JSON for queries/indexes. BB: `business_integrations.integration_id` column.

---

## 2. Product and inventory (precision)

Document in all three files:

**Product mapping**

- Default: **one NW `product_id` ↔ one BB `item_id`** (1:1); **variants** — document as **TBD**: either separate link rows per `item_unit` or single item with `quantity_label` mapping.
- **Barcode**: BB `items.barcode` unique per business; NW master has SKU/barcode; document **collision handling** (CONFLICT status, manual resolution).
- **Unit conversion**: BB `item_units` / `unit_conversions`; NW `quantity_label`; canonical order line must include `unit_name` + `quantity` + optional `conversion_factor` — unmapped unit → `UNMAPPED` line error.
- **Mapping lifecycle enum** (PROPOSED on `product_integration_links`): `ACTIVE`, `UNMAPPED`, `CONFLICT`, `DISABLED`.
- **Price ownership**: **TBD** in README decisions — doc must state BB POS price vs NW list price can diverge; no assumed “NW mirrors BB sale_price”.

**Inventory authority**

- **BB is stock authority** (movements + `stock_levels` / godowns).
- **NW `inventory_reservations` are marketplace reservation state only** — not source of truth for shop stock.
- Document **available-to-sell** API: derived from BB (default godown or aggregation policy — **TBD**), `computed_at`, `stale_after` / freshness SLA.
- Reservations: expiry aligned to order `expires_at`; **reconciliation** job when BB availability &lt; sum(active reservations).
- Never blind overwrite NW `inventory.quantity` from BB; push **availability signals** only.

---

## 3. Order lifecycle, invoice recovery, invariants (README + API_CONTRACTS)

**Canonical flow** (unchanged direction):

`NW Order → Webhook → BB online_orders → Accept → Finalize → NW Callback`

**Document explicitly:**

- Versioned **`order_payload`** with `schema_version: 1` (canonical schema in API_CONTRACTS; `online_orders.order_payload` stores raw + validated canonical subset).
- **Unmapped products**: line-level `mapping_status`; accept/finalize blocked or partial — **TBD** at freeze.
- **Duplicate webhook delivery**: idempotent via `event_id` + `uq_online_orders_business_external`.
- **Cancellation**: before BB accept; after accept before finalize; after invoice — separate transitions and stock/reservation release rules.
- **Finalize failure**: retry with same `command_id` / idempotency; online_order stays `pending` or `accepted` with `last_error`.
- **Partial line failure**: no partial invoice unless **TBD** approves — default doc position: **all-or-nothing finalize**.
- **Callback failure**: BB records `integration_events` outbound; NW ingests via webhook + `GET .../orders/{id}/billing-baba` poll; at-least-once delivery.
- **Manual vs auto invoice**: **TBD** — document both modes; default MVP **manual accept** in BB client.

**Invariant (bold in README):**

> One external marketplace order (`orders.id`) must never produce more than one finalized BB sales document.

Link `sales_document_id` uniquely when status reaches `completed`.

---

## 4. Idempotency and event responsibilities (DATA_MODELS — required table)

| Mechanism | Owner | Responsibility |
|---------|-------|----------------|
| `uq_online_orders_business_external` | BB | Prevent duplicate marketplace orders |
| NW `idempotency_keys` | NW | Duplicate `POST /v1/orders` |
| `integration_events` | BB + NW | Webhook **event_id** dedup, delivery status, retry scheduling — **not** command replay |
| `integration_sync_runs` | Primarily NW (+ optional BB) | Batch catalog/availability sync metrics |
| `sync_command_acks` | BB | Existing offline sync finalize commands — **do not reuse for Nazdikwala webhooks** |
| `integration_link_challenges` | BB (+ NW if needed) | One-time link challenge consumption |

**Do not add** redundant idempotency tables beyond this split.

---

## 5. API contracts — implementable requirements (API_CONTRACTS.md)

### Mandatory envelope fields (REST + webhooks)

Every integration request/response/event body documents:

- `schema_version`
- `event_id` (webhooks/events)
- `integration_id`
- `occurred_at` (ISO 8601 UTC)
- `idempotency_key` (mutations) / header `Idempotency-Key`
- `X-Request-Id` / `correlation_id`
- Pagination: `cursor`, `limit`, `next_cursor`
- Errors: `retryable: boolean`, stable `code`
- Rate limits: documented per route class (**TBD** numeric limits)
- Timeouts: client/server expectations (e.g. webhook ack within 10s)

### Webhook signing (canonical — document fully, not header name only)

**PROPOSED standard** (freeze at Contract Freeze Gate):

```text
signed_payload = "{timestamp}.{raw_body}"
signature = HMAC-SHA256(partner_secret, signed_payload)
Headers:
  X-Integration-Timestamp: <unix_seconds>
  X-Integration-Signature: hex(signature)
  X-Integration-Integration-Id: <uuid>
Replay window: reject if |now - timestamp| > 300s
```

NW→BB may retain alias `X-Nazdikwala-Signature` as deprecated name mapping to same algorithm — document one canonical algorithm.

### Health / status (not TBD in docs — define both)

| System | Route | Status |
|--------|-------|--------|
| BB | `GET /api/v1/integrations/nazdikwala/status` | **PROPOSED** — link state, last_event_at, last_error |
| NW | `GET /v1/vendors/me/integrations/billing-baba/status` | Extend existing GET or alias; **IMPLEMENTED** stub today |

### Payments / settlement

- Phase 1: **payment_reference only** on order/invoice callbacks (no duplicate capture in BB).
- Settlement reconciliation endpoints: **Phase 2 / blocked** — document in README, omit implementable schemas except placeholder **BLOCKED**.

### Mock APIs for Himanshu

- **Documented JSON fixtures** and example responses (same schemas as PROPOSED).
- **Do not** prescribe HTTP `501` as mock behavior — use local mock server / dev fixture flag returning `200` with fixture data.

---

## 6. DATA_MODELS revisions (summary)

**BB EXISTING:** `online_orders` — add note: store raw payload + validated canonical `schema_version`.

**BB PROPOSED:** `business_integrations`, `integration_link_challenges`, `integration_events` (inbound/outbound delivery), optional `integration_sync_runs`.

**NW EXISTING:** `vendor_integrations` — **PROPOSED column** `integration_id uuid`; keep `external_store_id` = BB `business_id`.

**NW PROPOSED:** `product_integration_links` (with `link_status` enum), `inventory_reservations` (marketplace-only), `integration_events`, `integration_sync_runs`.

---

## Document 1: README.md additions

Include:

- **Contract Freeze Gate** (see below) as gate before backend implementation.
- Security model summary (challenge link, partner auth ≠ integration_id).
- Stock authority vs reservation authority.
- Order/invoice failure matrix.
- `integration_contract_version`.
- Feature checklist with checkboxes referencing contract IDs (`BB-INT-*`, `NW-INT-*`).
- Team ownership (Ishu / Saksham / Himanshu) unchanged.
- Duplicate-repo note: same `contract_version`; sibling repo path.

### Contract Freeze Gate (mandatory section)

Before backend implementation starts, team signs off:

- [ ] Business linking + partner authentication model approved
- [ ] Product mapping rules + price ownership (**TBD** resolved or explicitly deferred)
- [ ] Inventory availability + reservation semantics approved
- [ ] Marketplace `order_payload` schema_version **1** frozen
- [ ] Order + invoice status enum mapping frozen
- [ ] Webhook signing + replay policy frozen
- [ ] Payment handling = reference-only confirmed
- [ ] API contracts reviewed by Ishu, Saksham, Himanshu

After freeze: parallel implementation against frozen `integration_contract_version`.

---

## Document 2 & 3

Follow revised sections 1–5 above. Cross-link README ↔ DATA_MODELS ↔ API_CONTRACTS.

---

## Cross-repo authoring workflow (revised)

0. Git branches.
1. **Contract consistency review** → chat summary.
2. **contract_version** + canonical schemas.
3. `API_CONTRACTS.md` (NW then BB, diff).
4. `DATA_MODELS.md` (both).
5. `README.md` (both).
6. Validation matrix + contract version equality check.

---

## Out of scope

Unchanged: no app code, migrations, extra docs, no edits to `05-api.md` / `API.md` unless user asks later.

---

## Post-execution chat summary

Report: review findings, `contract_version`, models (existing vs proposed), endpoint counts, **TBD list for freeze**, parallel work after gate.
