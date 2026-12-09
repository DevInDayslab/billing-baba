# Billing Baba AI — WhatsApp Assistant: Technical Implementation Plan

Status: **Proposal — no implementation started.** Based on a read of `apps/api`, `docs/`, and the client feature tree on `develop` @ `8ee74a3c`.

---

## 1. Key findings from the codebase

1. **The server already owns the hard business logic.** `apps/api` is a Fastify/Drizzle/Postgres modular monolith with full `sales`, `purchases`, `accounting` (payments), `parties`, `inventory`, `reports`, `dashboard`, `storage`, `subscription` modules. Tax (`calculateLineTax`, `sumDocumentTotals`), numbering (`assignDocumentNumber`), stock movements (`recordMovementAndUpdateStock`), ledger entries and payment allocation all run server-side inside `finalizeSalesDocument` / `finalizePurchase` / `PaymentService`. The AI layer can call these in-process; nothing needs to be re-implemented.
2. **Idempotent command path exists.** Sync commands (`finalize_sale`, `finalize_purchase`, `stock_adjustment`, …) are deduped by `(business_id, command_id)` + request hash (`sync_command_acks`). Pattern to copy for AI confirmations.
3. **AI document parsing already exists.** `purchase-document-parse.service` + `purchase-document-gemini.parser` take image/PDF (≤5 MB) and return a normalised `ParsedPurchaseDocument`. Gemini client (`@google/genai`, `GEMINI_API_KEY`, default `gemini-flash-latest`) is already in production use (barcode lookup, library enrichment). `zod` + `zod-to-json-schema` already dependencies (usable for tool schemas).
4. **Outbound WhatsApp exists, inbound does not.** `NotificationProvider` (`sendText/sendMedia/sendTemplate`) + `TwilioWhatsAppProvider`, `notification_send_log` idempotency, invoice PNG/PDF artifacts (`invoice-artifacts`, puppeteer-based) and signed public invoice links. There is **no inbound webhook, no conversation state, no media download, no buttons**.
5. **Webhook-hardening building blocks exist** under `modules/integrations/shared`: raw-body capture, HMAC middleware, idempotency, rate-limit, audit, crypto. Reusable for Meta signature verification and dedupe.
6. **Auth is account-phone based.** `accounts.phone` (unique) + MSG91 OTP → JWT (`account_id`, `business_id`, `role`). Memberships via `users` (role per business). `findOrCreateAccountByPhone` and `createSampleBusiness` exist.
7. **Licence/permission enforcement is route-level, not service-level.** `requireLicensedAccount` is attached by an `onRoute` hook; role permissions are enforced in the sync guard (`canSyncRowMutation`/`canSyncCommand`, `role-permission-registry`). Services only check business *membership*. **Calling services in-process from the AI layer bypasses licence and role checks unless the tool layer re-applies them.** This is the single biggest security gotcha.
8. **Composite operations are not transactional server-side.** `createDocument`, `addLine`, `finalizeDocument` are separate transactions (the desktop does create → lines → finalize locally, then pushes rows + a command). The AI needs a single atomic "create + finalize + pay" operation.
9. **Desktop computes reports locally** (Drift/SQLite: `features/reports`, `dashboard/application/local_business_metrics_service.dart`) while the server has a separate `reports` module. Numbers the AI quotes (server) must match what the desktop shows. Parity needs a verification suite.
10. **"Billing Baba Storage Drive" does not exist as a product yet.** There is storage foundation (`media_assets`, S3, purposes incl. `documents`, `document-attachments`) but no drive UI/categorisation/search.
11. **Website already teases the feature** (`WhatsAppDemo.tsx`, legal docs updated for AI purchase-bill features) — copy/claims must stay consistent.

---

## 2. Reuse vs build

| Need | Reuse | Build |
|---|---|---|
| Invoice/quotation/challan create, finalize, convert | `SalesDocumentService`, `finalizeSalesDocument`, `convertDocument` (+`assertValidConversion`) | Atomic `createFinalizePay` orchestrator; dry-run totals using same tax fns |
| Purchase bills + supplier invoice extraction | `PurchaseDocumentService`, `PurchaseDocumentParseService` | Generalise parser to sales-side/handwritten lists; item matching |
| Payments in/out, allocations | `PaymentService` | Tool wrapper + confirm flow |
| Party search/ledger/outstanding | `PartyService`, `PartyLedgerService`, `outstanding.repository` | Fuzzy name matching (Hinglish transliteration) |
| Inventory/stock/low-stock | `ItemService`, stock-level & reports (`/reports/low-stock`) | Fuzzy item matcher over catalogue |
| Analytics | `dashboard`, `reports` repositories (sales, purchases, P&L, party/item-wise) | Period resolver (NL → date range), read-only report tools; parity tests vs desktop |
| PDFs | `invoice-artifacts` (PDF + PNG), share tokens | Quotation/challan PDF via same renderer; WA media upload |
| Storage | `storage` module, `media_assets`, S3 provider | `drive` purpose, categories, text extraction/search, drive tools |
| LLM | `shared/gemini` client | Provider-agnostic `LlmClient`, tool loop, usage metering |
| Webhook security | `integrations/shared` (raw body, HMAC, rate-limit, idempotency, audit) | Meta signature verifier, wamid dedupe |
| Outbound messaging | `NotificationProvider` abstraction | Inbound adapter, interactive buttons/lists, media download, status callbacks |
| Auth/accounts | `AuthService`, `accounts`, `users`, sample business seed | WhatsApp identity linking, active-business selection, PIN |
| Licence | `AccountEntitlementService.assertBusinessOperational` | Call explicitly in tool layer; Razorpay payment-link flow in chat |
| Knowledge/support | Website content + `docs/` | KB build, retrieval, pricing from DB |

**Logic that exists only on the desktop and needs a secure server path:** (a) report/metrics calculations (verify parity, don't re-implement); (b) the create→lines→finalize composition; (c) draft-time totals preview (server has `computeLineTax`; expose as pure function); (d) any POS-only discount/loyalty rounding — audit `features/sale_screen` and `features/pos` against `sales-document.service`/`loyalty` during Phase 0.

---

## 3. WhatsApp provider: Twilio vs Meta Cloud API

| | Twilio (current) | Meta Cloud API (direct) |
|---|---|---|
| Time to start | Already integrated (outbound) | New adapter, WABA + number verification |
| Cost | Meta fees + Twilio per-message surcharge | Meta fees only |
| Interactive buttons/lists | Supported via Content API / quick-reply types; more indirection | Native `interactive` messages |
| Media in | Basic-auth fetch of `MediaUrl` | 2-step (media id → short-lived URL, bearer token) — must download immediately |
| Delivery status | Provider polls in current code (blocks ~4 s) | Webhook status events |
| Lock-in | Higher | Lower; abstraction already exists |

**Recommendation:** use **Meta WhatsApp Cloud API directly for the AI assistant on a dedicated Billing Baba AI number**, implemented as a second `NotificationProvider`/`WhatsAppChannel` behind the existing interface. Keep Twilio for current invoice/reminder notifications until a later migration (a number can only live on one WABA/BSP). Twilio stays a viable fallback for Phase 1 if WABA approval is slow. Replace the blocking `awaitDelivery` polling with status callbacks on the new path. Verify current Meta India pricing for user-initiated (service) vs business-initiated conversations before budgeting — do not rely on this document for rates.

---

## 4. AI model & integration approach

- **Primary: Gemini Flash-class** (already integrated, native image + PDF + audio input so Hindi/Hinglish voice notes need no separate STT, function calling + structured output, low latency/cost).
- **Escalation:** low-confidence extractions (handwriting, blurry bills) retry once on a stronger model (Gemini Pro-class). Keep an `LlmClient` interface so Claude/other can be swapped.
- **Decide with an eval, not opinion (Phase 0):** build ~200 labelled cases (Hinglish commands, handwritten lists, supplier invoices, voice notes). Compare 2–3 models on tool-call accuracy, extraction F1, p50/p95 latency, ₹/turn. Targets to agree up front (e.g. ≥95% correct intent/tool selection, 0 unconfirmed writes).
- **Cost:** budget per active business per month and enforce via `ai_usage` metering; expected order of magnitude is fractions of a rupee per text turn, more for image/voice — **measure in Phase 0**.
- Prompt caching for the static system prompt + tool schemas.

---

## 5. Function-calling architecture

```
Meta webhook ─► verify HMAC ─► dedupe wamid ─► enqueue (Postgres job) ─► 200 OK
                                                    │
                                          worker: per-phone serial lock
                                                    ▼
   resolve identity → session (active business, language) → load context
                                                    ▼
   media? download → store (media_assets, private) → pass to LLM
                                                    ▼
   LLM tool loop (max N steps) ── tools ──► ToolRegistry ─► existing services
                                                    │
                       read tools: execute, return JSON
                       write tools: create ai_pending_action + preview (dry-run totals)
                                                    ▼
                  send reply (text / interactive buttons / PDF media)
   button tap (signed action id) ─► ConfirmationService ─► atomic orchestrator ─► audit
```

**Rules**
- The LLM never receives `business_id`/`account_id` as arguments; the tool layer injects them from the verified session. Cross-tenant access is structurally impossible.
- Every tool declares: zod schema, `permissionModule + action` (checked against `role-permission-registry`), `licence: required`, `mutating: boolean`. Registry runs: session → licence (`assertBusinessOperational`) → permission → rate limit → handler.
- **Write tools never write.** They validate/normalise, resolve parties/items, compute a dry-run preview with the *same* tax/total functions, persist an `ai_pending_actions` row (payload + SHA-256, 10-min expiry), and return a preview. Only the confirm button (payload = pending-action id + hash) executes.
- Executor = new `WhatsAppActionExecutor` calling a **single-transaction orchestrator** (create doc + lines + finalize + optional payment) — add `createFinalizeSale/Purchase` service methods rather than composing HTTP/sync calls. Idempotency key = `pending_action_id` (unique), mirroring `sync_command_acks`.
- Previews rendered by code from stored payload, never from LLM prose, so the user confirms what will actually be written.
- Missing/ambiguous fields → tool returns `needs_clarification` with a list; the model asks the user. Product photos alone ⇒ item candidates only; quantity/price required.

**Initial tool set (~25):** `search_parties`, `get_party`, `get_party_ledger`, `get_outstanding(party|all, receivable|payable)`, `create_party*`, `search_items`, `get_stock`, `list_low_stock`, `create_item*`, `search_documents(type, party, date, number, amount, status)`, `get_document`, `send_document_pdf`, `propose_sale_invoice*`, `propose_purchase_bill*`, `propose_quotation*`, `propose_challan*`, `propose_convert_quotation*`, `propose_payment_in/out*`, `report_sales/purchases/profit/top_customers/top_items/pending_receivable/pending_payable/quotation_count` (fixed, parameterised), `drive_search/drive_save/drive_get`, `kb_search`, `link_business`, `switch_business`. (`*` = confirmation required.)

**No NL-to-SQL.** Analytics are fixed report tools wrapping existing repositories; the model supplies only `period` (enum or ISO range) and filters, and narrates returned numbers verbatim.

---

## 6. Data model (new, server-only unless noted — not in sync schema)

New schema `whatsapp` (Drizzle migration):
- `wa_identities` — `phone_e164`, `account_id`, `status(pending|active|revoked)`, `linked_at`, `pin_hash?`, `last_inbound_at`
- `wa_sessions` — `identity_id`, `active_business_id`, `language`, `state_json`, `summary`, `window_expires_at`
- `wa_messages` — `provider_message_id` **unique** (webhook dedupe), direction, type, text/ref, `media_asset_id`, status, tokens
- `wa_jobs` — Postgres queue (`FOR UPDATE SKIP LOCKED`), attempts, run_at (no new infra; pg-boss is an alternative)
- `ai_pending_actions` — kind, payload_json, payload_hash, preview, status(pending|confirmed|cancelled|expired|failed), `result_ref`, unique idempotency key
- `ai_audit_log` — identity, business, tool, args (redacted), outcome, entity ids, `source='whatsapp'`
- `ai_usage` — per account/business/day: tokens in/out, media seconds, model, ₹ estimate
- `drive_documents` (+ `media_assets` link) — category, title, extracted_text, tags, optional embedding (Phase 5)
- KB tables only if/when pgvector on Neon is adopted.

Synced entities: **no schema change required.** Documents written by the executor use the normal repositories, so `sync_version`/`updated_at` advance and desktop/mobile receive them on pull. Optional additive column `created_via` ('app'|'whatsapp') on sales/purchase documents for audit/UI badge.

---

## 7. Sync & consistency challenges

1. **Pull visibility:** verify server-side inserts through service paths bump `sync_version` and appear in `/sync/pull` (covered by existing sync tests; add a WhatsApp-created-doc test).
2. **Numbering:** server assigns final numbers at finalize; offline devices use `LOCAL-` numbers reconciled on push. Confirm WA-created invoices and an offline desktop don't collide on the same series (test with concurrent sequence).
3. **Stock:** WA sales reduce server stock; an offline device can sell the same stock → negative stock (existing behaviour). Surface in low-stock replies and document it.
4. **Edits/deletes from WhatsApp:** v1 = create + read + pay only. Edit/cancel/delete deferred (avoids conflicting with offline edits).
5. **Report parity:** AI quotes server reports; desktop shows local. Add parity tests on seeded datasets; show "as of last sync" caveat when device sync is stale.
6. **Business must exist in cloud:** WA works only for businesses with a cloud-synced company; first-time sync of a never-synced desktop business is a prerequisite message.

---

## 8. Security & reliability

- **Webhook:** `X-Hub-Signature-256` over raw body (reuse raw-body capture), verify token for GET challenge, respond 200 fast, dedupe by `wamid`, ordered per-phone processing, retry with backoff + dead-letter, replay window.
- **Identity linking:** (a) inbound sender number is Meta-authenticated; if it equals an `accounts.phone` it can bootstrap a link, but **first link requires a one-time code shown in the app** (Settings → Link WhatsApp) or a signed `wa.me` deep-link from the logged-in app, to defend against number recycling/SIM-swap. (b) Optional 4-digit PIN for confirmations above a business-set amount. (c) `revoke` from app + "STOP/UNLINK" in chat. (d) Unlinked numbers get only knowledge-assistant + onboarding.
- **Onboarding from WhatsApp:** create account via WhatsApp-verified phone (replaces MSG91 for this path — security review required), collect business name/address/GSTIN (validate with `gstin-validator` + `gstin` verify provider), create business, seed defaults; licence/trial via Razorpay payment link (Apple IAP not applicable). **Open question:** there is no explicit trial concept in the subscription module (`no_plan` default) — product must define trial rules.
- **Licence/role enforcement in tool layer** (finding #7) with tests that every mutating tool rejects unlicensed and under-privileged roles.
- **Prompt injection:** treat OCR/PDF/caption text as untrusted data in a delimited block; no tool that fetches URLs or sends to third parties; writes only via confirm button; tool args validated by zod + server-side resolvers (IDs must belong to session business); max tool steps; output never echoes raw tool JSON containing other users' data; per-tool amount sanity limits.
- **Rate limits & cost:** per-phone message rate, per-business daily AI budget by plan, media size caps (images ≤5 MB parse limit today; voice ≤ ~2 min), circuit-break on provider errors.
- **Data handling:** uploaded media in private S3 with signed URLs, virus/mime validation (existing storage policy), retention policy for `wa_messages` and raw media, PII redaction in logs, update privacy policy/DPDP notice (website legal docs already partially updated).
- **Audit:** every executed action recorded with `source=whatsapp`, pending-action id, message id.

---

## 9. Conversation, documents, confirmation flows

- **Context:** last ~10 turns + rolling summary + structured working memory (current party, selected business, open pending action). 24-h window tracked; outside window only approved templates can be sent (reuse existing templates for reminders).
- **Languages:** respond in user's language (EN/HI/Hinglish); store preference; transliteration-aware matching for names.
- **Image/handwritten flow:** download → store → LLM extraction (structured schema) → match items/party → confidence per field → clarification questions → preview (table: item, qty, unit, rate, tax, total from server calc) → `[Confirm] [Edit] [Cancel]`.
- **Voice:** pass audio to multimodal model; echo transcript in preview.
- **PDF out:** generate via existing renderer, upload to WhatsApp media, send as document; fall back to signed link.
- **Duplicates:** pending action unique key + content fingerprint (party+amount+items within N minutes) → "this looks like a duplicate of INV-123, create anyway?".

---

## 10. Phased plan (effort for 2 backend engineers + part-time QA; estimates are rough ±30%)

| Phase | Scope | Depends on | Effort |
|---|---|---|---|
| **0 – Foundations & spikes** | Eval set + model bake-off; Meta WABA/number approval started; parity audit of desktop vs server logic; sync/numbering spike; schema design; decide trial rules | — | 2 wks |
| **1 – Channel & identity** | Inbound webhook, queue, dedupe, Meta provider (text/media/buttons/status), identities, linking, sessions, audit, rate limit, usage metering | 0 | 3 wks |
| **2 – Read-only assistant** | Tool registry + guards; party/item/doc search, outstanding, stock, analytics tools, PDF send, multi-business switch, EN/HI/Hinglish | 1 | 3 wks |
| **3 – Confirmed writes** | Pending actions, atomic orchestrators, sale invoice, payment in/out, party/item create, quotation create/convert, challan | 2 | 4 wks |
| **4 – Image/voice billing & purchases** | Generalised extraction, matching, clarification loops, purchase bills from supplier invoices, voice | 3 | 4 wks |
| **5 – Onboarding & licensing** | WA signup, GSTIN verify, business setup, Razorpay link, trial | 1,3 | 2–3 wks |
| **6 – Knowledge assistant** | KB build from website/docs, retrieval (context-stuffing first, pgvector if needed), pricing from DB | 1 | 1–2 wks (parallelisable) |
| **7 – Storage Drive** | Define drive product (categories, search, UI in app) then WA tools | 1; product spec | 3+ wks (blocked on spec) |
| **8 – Hardening & launch** | Load/chaos tests, red-team prompt-injection suite, privacy/DPDP review, staged rollout (allow-list → beta → GA) | all | 2–3 wks |

Approx. **~20–26 engineer-weeks elapsed ≈ 4–5 months** with parallelisation (6 alongside 2–5). Meta number/business verification lead time is the likeliest schedule risk.

## 11. Risks

| Risk | Mitigation |
|---|---|
| Licence/permission bypass via in-process calls | Mandatory guard in registry; per-tool negative tests |
| LLM mis-extraction creates wrong financial record | Mandatory preview/confirm, field-level confidence, clarification, no auto-assume |
| Report mismatch vs desktop | Parity test suite; "as of last sync" |
| Duplicate/ordering issues from webhook retries | wamid unique, per-phone serial lock, idempotent executor |
| Meta approval/pricing changes | Provider abstraction; Twilio fallback |
| Cost overrun | Metering + budgets + model tiering |
| Number-recycling/account takeover | App-issued link code, PIN, revoke |
| Storage Drive undefined | Gate Phase 7 on product spec |
| Hindi/handwriting accuracy | Eval-driven model choice, escalation model, human-readable previews |

## 12. Open questions for product/engineering

1. Trial rules and which plans include WhatsApp AI (usage limits)?
2. Dedicated AI number vs reuse of current Twilio sender?
3. Should staff roles (salesman etc.) use WhatsApp, or owner/admin only in v1?
4. Edit/cancel/delete invoices over WhatsApp — in scope for v1?
5. Retention period for WhatsApp transcripts and uploaded media?
6. Is the Storage Drive spec (categories, UI) defined anywhere beyond the storage foundation plan?
7. Confirm Hosting (Railway) can run a worker process alongside the API, or whether to run the queue worker in-process.
