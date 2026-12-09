# Billing Baba AI — Implementation Plan (Phase 2, Feature 2)

Status: **Draft for review.** Scope source: [phase-2-scope.md](./phase-2-scope.md) §3.2. Deeper technical analysis: [whatsapp-ai-assistant-plan.md](./whatsapp-ai-assistant-plan.md).

---

## 1. What we are building (v1)

An assistant, delivered on **WhatsApp via Twilio**, that lets a **paid business owner**:

1. **Create sales invoices and quotations** from a text message (English / Hindi / Hinglish), with a preview and an explicit confirmation before anything is saved.
2. **Add parties** (customers / suppliers).
3. **Ask business questions** answered from real data (sales, purchases, pending receivables/payables, top customers, stock).
4. **Ask accounting-term questions** (challan, quotation vs invoice, GST terms).
5. **Get software help / FAQ** (how to create a purchase bill, renew licence, add a party, troubleshooting).
6. Receive created invoices / quotations as **PDFs on WhatsApp**.

**Access rules (decided):** owner role only; paid (licensed) accounts only; no product-level message cap (technical abuse limits still apply). Unlicensed users never reach the assistant (they only see the onboarding/purchase flow, a separate feature that shares this channel).

**Not in v1:** editing/cancelling/deleting documents, purchase bills, recording payments, image / handwritten-bill and voice-note billing, Storage Drive. The architecture is built so these are added as new tools later without redesign.

---

## 2. Principles

1. **The AI never writes to the database and never calculates money.** It chooses tools; existing Billing Baba services compute tax, totals, numbering, stock and ledgers.
2. **Every financial record needs an explicit confirmation** of a preview that is rendered by code from the stored payload, not by the model.
3. **Tenant isolation is structural:** `business_id` / `account_id` are never model-controlled; the server injects them from the verified session.
4. **Reuse before build:** call existing services in-process; do not call our own HTTP API.
5. **Provider-agnostic:** the AI core talks to an internal channel interface; Twilio is one adapter.

---

## 3. Architecture

```
Twilio WhatsApp ──► POST /webhooks/whatsapp  (verify X-Twilio-Signature, dedupe MessageSid)
                          │  respond 200 immediately
                          ▼
                    wa_jobs (Postgres queue) ──► worker (serial per phone)
                          ▼
   Identity: phone → account → owner? licensed? → active business
                          ▼
   Context: last turns + summary + working memory (pending action, last party)
                          ▼
   LLM (Gemini Flash-class) tool loop ──► ToolRegistry ──► existing services
        read tools ............ execute, return data
        write tools ........... create ai_pending_action + preview (no DB write to books)
                          ▼
   Reply via Twilio (text / quick-reply buttons / PDF media)
                          ▼
   User taps Confirm (or replies "1"/"yes") ──► ConfirmationService ──► Action Executor
                          ──► atomic transaction (create + lines + finalize) ──► audit log ──► PDF reply
```

### 3.1 Components (new, under `apps/api/src/modules/ai-assistant/`)

| Component | Responsibility |
|---|---|
| `whatsapp-webhook` | Signature verification, payload parsing, dedupe, enqueue |
| `channel/` (`ChannelAdapter` + `TwilioChannel`) | Inbound normalisation; outbound text, buttons, media; status callbacks |
| `identity/` | Phone ↔ account link, owner/licence checks, active business |
| `session/` | Conversation state, context window, summarisation |
| `llm/` (`LlmClient` + `GeminiClient`) | Model call, tool-calling loop, token usage |
| `tools/` | Tool registry; one file per tool; zod schemas; permission + licence guard |
| `actions/` | Pending actions, confirmation, executors, duplicate protection |
| `knowledge/` | Accounting glossary + product FAQ retrieval |
| `usage-audit/` | Usage metering, rate limits, audit log |

### 3.2 Reuse map

| Capability | Existing code reused |
|---|---|
| Create document / lines / finalize | `SalesDocumentService` (`createDocument`, `addLine`, `finalizeDocument`), `finalizeSalesDocument` |
| Quotation → invoice | `SalesDocumentService.convertDocument` (+ `assertValidConversion`); quotation = `estimate` type |
| Tax & totals | `calculateLineTax`, `sumDocumentTotals` (dry-run for previews) |
| Numbering / series | `ensureDocumentSequence`, `assignDocumentNumber` |
| Parties | `PartyService` / `createPartyBodySchema`; dedupe by mobile already supported |
| Items & stock | `ItemService`, stock-level services |
| Analytics | `reports` + `dashboard` repositories (sales, purchases, outstanding, profit, party/item-wise) |
| PDF | `invoice-artifacts` (`InvoiceArtifactService.ensurePdf`) + signed URLs |
| Twilio send | `TwilioWhatsAppProvider` (extend, do not replace) |
| Licence | `AccountEntitlementService.assertBusinessOperational` |
| Idempotency / rate limit / audit patterns | `integrations/shared/*`, `sync_command_acks`, `notification_send_log` |
| Gemini | `shared/gemini/gemini-client.ts` |

---

## 4. Tool catalogue (v1)

Every tool declares: zod schema, `readOnly | mutating`, required role (owner), licence check. Business/account IDs are injected, never in the schema.

**Read tools**
- `search_parties(query)` · `get_party(id)` · `get_party_outstanding(id)`
- `search_items(query)` · `get_item_stock(id)` · `list_low_stock()`
- `search_documents({type, party, date_range, number, status, amount})` · `get_document(id)`
- `report_sales(period)` · `report_purchases(period)` · `report_outstanding(receivable|payable)` · `report_top_customers(period)` · `report_top_items(period)` · `report_profit(period)` · `count_documents(type, period)`
- `kb_search(query)` (glossary + FAQ)
- `send_document_pdf(id)`

**Write tools (create a pending action only; nothing is saved until confirmed)**
- `propose_sale_invoice({party, lines[{item, qty, unit?, rate?}], payment?, date?})`
- `propose_quotation({party, lines[...], validity?})`
- `propose_convert_quotation({quotation, target: tax_invoice | ...})`
- `propose_create_party({name, mobile, type, gstin?, state?})`

Analytics are **fixed report tools**; the model supplies only a period/filter. No natural-language-to-SQL.

---

## 5. Key flows

### 5.1 Create invoice (text)
1. User: "Sharma ji ko 10 kg chawal 50 rate se bill bana do".
2. Model calls `search_parties("Sharma")` and `search_items("chawal")`.
3. Ambiguity (two Sharmas, unit unclear, rate missing) → assistant asks a short question. **It never guesses party, quantity or price.**
4. `propose_sale_invoice` validates, resolves IDs, dry-runs tax/totals with the same functions finalize uses, stores `ai_pending_actions` (payload + hash, 10-min expiry), returns preview.
5. Reply: items, rates, tax, total, party, series → `[Confirm] [Cancel]` (fallback: "Reply 1 to confirm, 2 to cancel").
6. Confirm → executor runs **one transaction**: create document → add lines → finalize (stock, ledger, number). Result stored against the pending action (unique key = duplicate protection).
7. Assistant replies with invoice number, total, and PDF.

### 5.2 Quotation → invoice
Same flow with type `estimate`; later "convert Q-123 to invoice" → `propose_convert_quotation` → confirm → `convertDocument`.

### 5.3 Add party
Mobile is mandatory in the existing party schema, so the assistant must ask for it if missing. Existing mobile match → "Party already exists" (no duplicate).

### 5.4 Business questions
Model picks a report tool + period; tool returns numbers; the reply states them verbatim with the period and "as of last sync" note. If data is unavailable, it says so.

### 5.5 Knowledge / FAQ
Curated markdown (glossary, product how-tos, pricing pulled from `subscription_plans`, never hard-coded) injected via retrieval. Initially small enough to keep in the prompt with caching; vector search only if it outgrows that.

### 5.6 Gatekeeping on every message
Unknown number → onboarding/help only. Known number but not owner, or unlicensed → friendly refusal with upgrade path. Multiple businesses → ask/remember active business ("switch to X").

---

## 6. Data model (new, server-only, not synced)

| Table | Purpose |
|---|---|
| `wa_identities` | phone ↔ account, status, linked_at, optional PIN hash |
| `wa_sessions` | active business, language, rolling summary, working memory, 24-h window |
| `wa_messages` | `provider_message_id` unique (dedupe), direction, type, text, media ref, tokens |
| `wa_jobs` | Postgres job queue (`FOR UPDATE SKIP LOCKED`), attempts, run_at |
| `ai_pending_actions` | kind, payload, hash, preview, status, expiry, result ref, unique idempotency key |
| `ai_audit_log` | tool, redacted args, outcome, created entity ids, `source=whatsapp` |
| `ai_usage` | per account/day tokens, model, cost estimate |
| `ai_kb_articles` | optional, if KB moves out of the repo |

Optional additive column `created_via` on sales documents (`app` / `whatsapp`) for audit/UI badge. **No changes to synced business tables are required**; documents created by the executor appear on devices through normal sync pull.

---

## 7. Security and reliability

- **Webhook:** validate `X-Twilio-Signature` against the full URL + params (Twilio SDK `validateRequest`); respond 200 quickly; dedupe on `MessageSid`; per-phone serial processing; retry with backoff; dead-letter.
- **Identity linking:** the sender number is carrier-verified by WhatsApp; first link additionally requires a one-time code shown in the app (Settings → Link WhatsApp), preventing takeover via recycled numbers. Optional PIN above an amount threshold. "Unlink" from app or chat.
- **Authorization in the tool layer (critical):** services only check business *membership*, and licence enforcement is attached to HTTP routes, so calling services in-process **bypasses licence and role checks**. The tool registry must enforce: owner role, licence (`assertBusinessOperational`), tool permission, rate limit, **before** any service call. Every tool gets negative tests (unlicensed, non-owner, wrong business).
- **Prompt injection:** pending actions only change state via confirmation; the model has no tool that fetches URLs or messages third parties; tool inputs are re-validated by zod and by server-side ID resolution against the session business; max tool-loop steps; sanity limits on quantities/amounts (confirm-twice above threshold).
- **Duplicates:** unique pending-action key; content fingerprint (party + total + lines within N minutes) triggers a "looks like a duplicate of INV-… create anyway?" prompt.
- **Cost/abuse:** unlimited for paid owners, but per-minute rate limit, max tool-loop steps, per-day spend alert, kill switch.
- **Privacy:** redact logs, retention policy for `wa_messages`, privacy policy/DPDP wording (AI + WhatsApp), no raw tool JSON exposed to the user.

---

## 8. Twilio specifics (staying on Twilio)

- Inbound arrives as form-encoded webhook (`From`, `Body`, `MessageSid`, `NumMedia`, `ButtonText`/`ButtonPayload` for replies).
- Buttons: use Twilio Content API quick-reply content within the 24-h session. **Verify in Phase 0** how sender approval, session buttons and India delivery behave; the numeric-reply fallback ("1 = Confirm") is mandatory regardless.
- PDF delivery: send via `mediaUrl` using signed URLs (existing storage); keep the existing rule that only non-empty media URLs are sent.
- Replace the current blocking `awaitDelivery` polling for assistant replies with status-callback handling (polling blocks ~4 s per message).
- Need a dedicated WhatsApp sender for the assistant; approval lead time is the main external dependency.
- Abstract everything behind `ChannelAdapter` so a later Meta Cloud API move touches one adapter.

---

## 9. Model and prompting

- **Primary:** Gemini Flash-class (already integrated; low latency/cost; reliable function calling). Interface allows swapping.
- **Eval before commitment (Phase 0):** ~150 labelled messages in English/Hindi/Hinglish covering invoice creation, ambiguity, party creation, analytics questions, FAQ, and adversarial/injection prompts. Compare 2–3 models on tool-selection accuracy, argument accuracy, hallucination rate (any invented number = fail), latency, ₹/turn. Agree pass thresholds up front (e.g. 0 unconfirmed writes, ≥95% correct tool choice).
- System prompt: role, language policy, "never assume missing values", "numbers only from tools", output format; static prompt + tool schemas cached.
- Responses short, WhatsApp-friendly, mirror user language.

---

## 10. Phased delivery

Estimates are rough (±30%) for **2 backend engineers + part-time QA + product input**. Weeks are elapsed time.

| Phase | Deliverable | Key tasks | Depends on | Time |
|---|---|---|---|---|
| **0 – Spikes & eval** | Go/no-go inputs | Twilio sender request + button/session test; model bake-off + eval set; verify sync pull of server-created invoices; verify numbering with offline device; decide KB source; finalise schema | — | 1.5–2 wks |
| **1 – Channel & identity** | Working WhatsApp pipe | Webhook + signature, queue, dedupe, `TwilioChannel`, identities + link-code flow in app, owner/licence gate, sessions, audit, rate limit | 0 | 3 wks |
| **2 – Read-only assistant** | Q&A and lookups | Tool registry + guards, party/item/document search, stock, report tools, period parser, KB (glossary + FAQ), PDF resend, EN/HI/Hinglish prompts | 1 | 3 wks |
| **3 – Confirmed writes** | Invoice/quotation/party creation | Pending actions, atomic executor (create+lines+finalize), dry-run preview, confirm UX + fallback, duplicate guard, quotation convert, PDF reply | 2 | 4 wks |
| **4 – Hardening & beta** | Safe launch | Injection/red-team suite, negative-permission tests, load + retry/chaos tests, report-vs-desktop parity checks, cost dashboards, privacy copy, allow-list beta with real owners | 3 | 2–3 wks |
| **5 – GA** | Rollout | Staged rollout to all paid owners, monitoring, support runbook | 4 | 1 wk |

**Total ≈ 14–16 weeks** to GA; a usable internal alpha (read-only) at ~week 6–7. Sender approval lead time can extend Phase 1 start.

Parallel work that does not block this plan: admin panel, coupons, referral, backup, offline hardening. **WhatsApp onboarding/purchase** reuses Phase 1 (channel + identity) and should be scheduled right after it; AI Phase 2+ continues in parallel.

---

## 11. Testing strategy

- **Unit:** each tool (validation, guards), preview math vs `finalizeSalesDocument` results (golden cases incl. GST/IGST, discounts, units), duplicate-guard, session/context building.
- **Integration (Bun test, Postgres):** webhook → job → reply with a fake channel; confirm → document exists, stock/ledger/number correct, appears in sync pull; unlicensed/non-owner/wrong-business rejections; replayed webhook = one document.
- **Eval harness (CI-runnable):** fixed conversation set run against the model; tracks accuracy and regressions per prompt/model change.
- **Red team:** prompt-injection strings inside party/item names and notes; cross-tenant ID attempts; amount manipulation.
- **Manual UAT:** real owners in Hinglish on real devices.

---

## 12. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Licence/role bypass via in-process service calls | Unpaid or unauthorised use / data exposure | Mandatory guard in registry + negative tests per tool |
| Wrong invoice created | Financial/legal | Mandatory preview + confirm, ask-don't-assume, duplicate guard, amount limits |
| Twilio sender approval delay / button limits | Schedule | Start request in Phase 0; numeric-reply fallback |
| Report numbers differ from desktop (local SQLite vs server reports) | Trust | Parity tests; "as of last sync" caveat |
| Offline-created data not yet synced | Wrong answers/stock | State freshness in replies; stock check at finalize |
| Hindi/Hinglish accuracy | Poor UX | Eval-driven model choice; clarifying questions |
| Unlimited use cost | Margin | Rate limits, spend alerts, kill switch, track ₹/active owner |
| Concurrent messages / retries | Duplicates | Serial per-phone queue + unique keys |
| Mobile required for party creation | Friction | Conversation asks for it; never fabricate |

---

## 13. Decisions

**Decided**
1. **Dedicated WhatsApp number exists**: sender +91 95845 58455, display name "BILLING BABA", online on Twilio (WA Messaging, 80 MPS). Still to do: profile picture (logo).
2. **Same behaviour as the app:** AI-created documents use the **exact same document series, numbering, tax rules and defaults as a person using the app**. There must be no visible difference except an optional "created via WhatsApp" marker. The executor therefore calls the same finalize/numbering code and takes the business's default series for the document type (no AI-specific series).
3. **Invoices are created unpaid** unless the owner states a payment (recording payments by AI is a later version).
4. **Quotation validity default: 15 days**, overridable per quotation.
5. **Branch:** all work happens on `feat/billing-baba-ai` (cut from `develop`).

**Still open**
1. Owner of the FAQ/glossary content (product team) and format.
2. Pass thresholds for the eval (see §9); first results: 25/25 on a 25-case mocked eval.

## 14. Definition of done (v1)

- Paid owner can, entirely in WhatsApp, create and receive an invoice or quotation PDF, add a party, ask the listed business questions, and get FAQ/accounting answers.
- 0 documents created without confirmation; replayed messages never double-create.
- Unlicensed and non-owner users are refused (tested).
- Numbers shown match the app for the same business and period (parity suite green).
- Audit log shows every action with source `whatsapp`; usage and cost visible.
- Eval thresholds met; red-team suite passes.
