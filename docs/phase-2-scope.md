# Billing Baba — Phase 2 Scope

Status: **Draft for review.** This document defines *what* Phase 2 includes. Implementation planning, estimates and sequencing come afterwards, as a separate document.

Related: [WhatsApp AI technical analysis](./whatsapp-ai-assistant-plan.md) (input for items 2 and 3 only).

---

## 1. Purpose

Phase 1 delivered the offline-first billing, inventory, parties, purchases, payments, reports and sync platform, plus subscriptions and collaboration. Phase 2 focuses on **growth, assistance and operability**:

- **Grow** the customer base (coupons, referrals, WhatsApp onboarding).
- **Assist** users with an AI assistant on WhatsApp and in-product.
- **Operate** the business (admin panel, licence management).
- **Harden** the core product (stronger offline use, local backup).
- **Win switchers** by letting businesses bring their existing data from Tally, Vyapar and Busy.

## 2. Scope at a glance

| # | Feature | Area | Type | Status |
|---|---------|------|------|--------|
| 1 | Coupon codes at checkout | Subscriptions / Payments | New | ✅ Done |
| 2 | Billing Baba AI assistant | AI | New | 🟡 Built, not yet validated end to end |
| 3 | WhatsApp integration (onboarding, Storage Drive) | WhatsApp | New | 🟡 Built, not yet validated end to end |
| 4 | Refer & Earn | Growth | New | ✅ Done (share link page and manual adjustment added 2026-12-10) |
| 5 | Admin panel (roles, stats, licence management) | Internal tooling | New | ✅ Done and live (admin-billingbaba.vercel.app) |
| 6 | Improved offline capability | Client / Auth / Licensing | Improvement | ✅ Done; tested on macOS, Windows testing in progress |
| 7 | Backup to computer | Client / Backup | Improvement | ✅ Done; tested on macOS, Windows testing in progress |
| 8 | Import from Tally, Vyapar and Busy | Onboarding / Data | New | ✅ Done; tested on macOS, Windows testing in progress |

Legend: ✅ done · 🟡 partly done or not yet verified · ⬜ not started.
Status as of 2026-12-10, checked against the code on `develop` (commit `9532933f`) and production. "Done" means built, tested locally and merged or committed; see each section for what was and was not verified.

### What is left

Build work:
1. **WhatsApp (3.3):** sending purchase bills to a supplier outside WhatsApp's 24-hour window (needs a second approved Twilio template and a small code change).
2. **Not committed:** in-app AI chat (3.2); asking for a coupon inside the WhatsApp chat after sign-up (3.1).

Setup:
- Turn on automatic renewal reminders in the admin panel (Licence expiry > Automatic WhatsApp reminders).
- Admin reset emails: `EMAIL_FROM` is `onboarding@resend.dev`, which only delivers to the Resend account owner. Verify a domain in Resend and change it.
- Vercel: GitHub-triggered deploys fail on the Hobby plan with a private organisation repository; deploy with the Vercel CLI (`vercel deploy --prod`) or upgrade.

Done on 2026-12-10: licence signing key on Railway (matches the app's `lk-20261205`) and in the local `.env`; renewal reminder template approved and set; migration 0111 run; `RESEND_API_KEY`, `EMAIL_FROM`, `ADMIN_PANEL_URL` on Railway; API redeployed; admin panel live at admin-billingbaba.vercel.app; website with the `/r/:code` page live.

Verification work (built, not yet signed off):
- Offline, backup and import on Windows (macOS done).
- A real Razorpay payment with a coupon and with a referral; a full WhatsApp sign-up with a real payment.
- End-to-end AI assistant sign-off with real owners on the live number; integration tests for the AI and WhatsApp modules (only unit tests exist).
- Drive, media and the Flutter coupon and Refer & Earn screens on real devices.

Decisions still open: see section 7 (referral cap, success metrics).

---

## 3. Feature scope

### 3.1 Coupon codes at checkout

**Goal:** let users apply a coupon when buying or renewing a licence, reducing the payable amount.

**In scope**
- Coupon entry field in the checkout / buy-licence flow (desktop and mobile).
- Server-side validation: valid, active, not expired, usage limit not exceeded, applicable to the selected plan/duration, per-user limit.
- **Discount type: percentage only.** Each coupon has one percentage (X%) set by an admin; no flat-amount coupons.
- Discounted amount passed to the payment gateway order; price breakdown shown (original, discount, payable).
- Redemption recorded against the payment; coupon usage counts updated only on successful payment.
- **Per-coupon tracking:** for every coupon code, the admin panel shows how many checkouts were started, how many completed (paid), discount given and revenue generated, with the list of purchases that used it.
- **Admins create and manage coupons** (code, percentage, validity dates, usage limit, applicable plans), disable them, and view usage and reporting (see 3.5).

**Decided:** coupons apply to the **Razorpay** checkout only (not Apple in-app purchases, whose pricing Apple controls).

**Out of scope (for now):** stacking multiple coupons; coupons on Apple in-app purchases.

**Today:** no coupon support. Checkout creates an order at catalogue price (`subscription.service.createOrder`).

**Status: ✅ Done.** Percentage coupons with cap, validity, total and per-account limits and plan applicability; server-side validation and preview endpoint; Razorpay charged the discounted amount; redemption recorded in the paid-payment transaction (idempotent, abandoned checkouts do not consume it); admin create / edit / deactivate with per-coupon started, paid, discount and revenue reporting; coupon field on mobile and desktop checkout; WhatsApp payment links accept a coupon code in the API. Live on the production API.
Not verified: a real Razorpay payment with a coupon; the Flutter coupon UI on a device. Left for later: asking for a coupon inside the WhatsApp chat flow.

### 3.2 Billing Baba AI

**Goal:** an assistant that performs everyday billing tasks and answers questions, in English, Hindi and Hinglish.

**In scope**
- **Create sales invoices and quotations** from natural-language requests, with a preview and explicit user confirmation before anything is saved.
- **Add parties** (customers and suppliers).
- **Answer business questions** from real data (sales, purchases, outstanding receivables/payables, top customers, stock), never from AI estimates.
- **Explain accounting terminology** (e.g. challan, quotation vs invoice, GST terms).
- **Software guidance and FAQ support** (how to create a purchase bill, renew a licence, add a party, troubleshooting).
- All financial values (tax, totals, numbering, stock, ledgers) computed by existing Billing Baba logic, not by the AI.
- Business-level data isolation, role/licence checks and audit trail.
- **Access:** available to the **business owner only** (not manager or staff roles), and only for **paid (licensed) accounts**, with **no message cap** on paid plans. Free/unlicensed users do not get the assistant; they only get the WhatsApp onboarding and purchase flow (see 3.3). Technical abuse protection (per-minute rate limits, spend alerts) still applies so "unlimited" cannot be exploited, but there is no product-level quota.

**Delivery channel:** WhatsApp first (see 3.3). In-app chat entry point is a possible later extension; not committed in this scope.

**Out of scope (for now):** deleting documents through AI; changing documents that already have a payment (app only). Editing and cancelling documents, purchase bills, payment recording and image/handwritten-bill billing were first listed here as later candidates; they have since been built (see Status).

**Today:** no assistant. Existing building blocks: Gemini integration, supplier-invoice parsing, sales/party services, reports.

**Status: 🟡 Built, not yet validated end to end** (`apps/api/src/modules/ai-assistant`, test plan in [billing-ai-test-guide.md](./billing-ai-test-guide.md)).
- ✅ WhatsApp assistant on Gemini with a tool loop (up to 6 steps per message). Before every tool: owner role, fresh licence check, 60 tool calls per minute per account, strict input validation. Business and account are never chosen by the model. Every tool run is audit-logged (tool and outcome, not message text). Daily cap of 3 million tokens per account as an abuse and cost guard.
- ✅ Business questions from real data: business summary, profit, outstanding, party balance, top customers, low stock, document search and counts, PDF resend. Product FAQ and accounting terms through a knowledge search.
- ✅ Prepare, then confirm: sale invoice, quotation, delivery challan, quotation to invoice, party, item, and several new parties and items in one approval. Preview built by code with Confirm / Edit / Cancel (or 1 / 2 / 3); expires after 10 minutes; a double tap creates one document. Documents are created through the app's own services (same series, numbering, tax, stock and ledger), then the PDF is sent.
- ✅ Built beyond the original scope: purchase bills; payments received and made (updated PDF re-sent); edit (corrected replacement) and cancel of documents without payments; voice notes (reply starts with "I heard", and voice never confirms); reading photos and PDFs of bills; invoice look from chat (three A4 templates, logo, signature, terms, print toggles, UPI QR, business name); sending a document to the party on WhatsApp (see 3.3).
- ✅ Line details from WhatsApp: serial number, batch, model number, manufacturing and expiry date and size on invoice, quotation and challan lines (only when the owner states them; not on purchase bills). They are kept when editing and when a quotation becomes an invoice, and they print under the item name on all PDFs (server templates and the app's own prints).
- ✅ Template in the app: Settings > Print (Regular / A4) shows Standard, GST commercial and Modern with accent colours. The choice is synced, matches what WhatsApp sets, and the app's own A4 prints use it (thermal receipts are unchanged).
- ✅ Template layout settings for Commercial and Modern, including landscape, in both the app's prints and the server PDFs; the print settings screen warns before leaving with unsaved changes.
- ⬜ In-app chat entry point (not committed in this scope).
Not verified: end-to-end sign-off with real owners on the live number. Automated tests are unit tests only (`apps/api/tests/unit/ai-assistant`, `apps/api/tests/unit/whatsapp`); there are no integration tests for this module.

### 3.3 WhatsApp integration

**Goal:** let users start and run parts of their business through WhatsApp.

**In scope**
- **Full onboarding via WhatsApp, end to end:** a new user can register, enrol their business on Billing Baba and **buy a plan** without installing or opening the app. Steps: create account (WhatsApp-verified number), collect business name, address, GSTIN (validated) and basic settings, create the business, then purchase a licence in chat (Razorpay payment link; coupons and referral codes can be applied). On successful payment the licence is activated and the user is told the assistant is now unlocked.
- Link an existing Billing Baba account securely, and support users with multiple businesses.
- Accounts created this way still need to be usable in the Billing Baba app (same account/phone), and the business must reach the user's devices via sync.
- **Billing Baba Storage Drive via WhatsApp:** upload documents (PDFs, images, invoices, receipts), automatic categorisation, natural-language search, retrieve documents back on WhatsApp, kept in sync with the user's Billing Baba account.
- Inbound/outbound text, media (images, PDFs), voice notes and confirmation buttons; persistent conversation context; secure webhook handling.

**Dependencies / open points**
- **Storage Drive:** built on WhatsApp and in the app (2 GB per owner account, see Status). Categories and quotas can still be revisited.
- WhatsApp provider: decided to stay on Twilio. The assistant's sender (+91 95845 58455, "BILLING BABA") is live on Twilio.
- **No trial is defined**: free users can onboard and buy, but do not get the AI assistant. If a trial is wanted later, it needs separate rules.
- Apple in-app purchase is not available in WhatsApp; the purchase flow is Razorpay-based.

**Today:** outbound WhatsApp notifications (invoices, reminders) via Twilio only; no inbound handling.

**Status: 🟡 Built, not yet validated end to end** (`apps/api/src/modules/whatsapp`, `apps/api/src/modules/drive`, `apps/api/src/modules/media`).
- ✅ Inbound pipe: Twilio webhook with signature check, duplicate deliveries ignored, Postgres job queue with retries (3 attempts) and recovery of stuck jobs. Switched by `WHATSAPP_ASSISTANT_MODE` (`off`, `log`, `echo`, `assistant`).
- ✅ Onboarding in chat: welcome menu, name, business name and type, state, GSTIN (validated), address, email, summary with edit, plan list from the database, Razorpay payment link. After payment the business is created and the user is told on WhatsApp (checked every 10 seconds). The business is created after payment because only a licensed account can add a business with a GSTIN.
- ✅ Linking existing accounts: code from the app (Settings > WhatsApp > Link a number), sent as `LINK 12345678`; up to 3 numbers per account; lock after repeated wrong codes. Owners with several businesses choose one and can `switch`. `STOP` turns access off for that number.
- ✅ Storage Drive via WhatsApp: 2 GB per account, enforced in the database. Non-bill documents are saved automatically with title, category, summary and their text. Files can be found by content, sent back, deleted after confirmation, and usage can be checked. An upload link (valid 30 minutes) takes files over WhatsApp's 16 MB limit.
- ✅ Text, voice notes, images, PDFs and quick-reply buttons (typed numbers work too). Context is the last 12 messages.
- 🟡 Sending a document to a party: customer documents fall back to the app's approved template message when WhatsApp's 24-hour window is closed. Purchase bills reach a supplier only if the supplier messaged the Billing Baba number in the last 24 hours; otherwise the owner is asked to forward the PDF.
- ✅ Coupon and referral codes in the chat onboarding: after the plan is chosen the user can send a code or SKIP. A coupon shows its discount and goes into the payment link; otherwise the code is tried as a referral code (same rules as the app). One coupon and one referral code can both be used. Changing the plan removes the coupon.
- ✅ Drive screen in the app (desktop menu and mobile menu): usage bar, search, category filter, upload (streamed, up to the free space), open, share and delete. Free (unlicensed) businesses see a locked screen with an Upgrade button. The owner can give or take away Drive access for each member of the business; members with access use the owner's Drive and 2 GB (table `drive_access_grants`, migration 0106).
- ✅ Drive after a plan expires: 45 days of read-only access (view and download, no upload or delete); the app shows the read-only state and its end date.
Not verified: a full WhatsApp sign-up with a real payment; Drive and media flows on real devices.

### 3.4 Refer & Earn

**Goal:** drive acquisition through user referrals with trackable rewards.

**In scope**
- Unique referral code/link per user.
- Referral capture at signup/onboarding (app and WhatsApp).
- Referral tracking: referred user, status (signed up → purchased), timestamps.
- **Reward: 30 extra licence days** added to the referrer's licence when the referred user completes their first paid licence purchase. Reward history visible to the user.
- Fraud controls: no self-referral, one reward per referee, limits per user.
- Admin visibility and configuration of reward rules and manual adjustment (see 3.5).

**Decided:** the reward is extra licence days (30), not cash or credit. Rewards are not redeemed through coupons.

**Also decided:** the **referred user gets no benefit**. The referrer's 30 days are granted only after the referred user's **first paid purchase** succeeds (not on signup).

**Still to confirm:** cap on total reward days per referrer. (A referrer with no active licence gets the days banked for the next purchase; built.)

**Today:** nothing existed before Phase 2.

**Status: ✅ Core done** (merged to `develop` and live on the production API; see [refer-and-earn.md](./refer-and-earn.md)).
- ✅ Unique referral code per account, shown in the app with copy and share
- ✅ Code capture in the app: Refer & Earn page and a "Did a friend refer you?" box at checkout (before the first purchase, within 14 days of sign-up)
- ✅ Tracking: referred user, status (joined, bought a licence), timestamps; reward history shown to the user
- ✅ Reward: 30 extra licence days to the referrer on the referred user's first paid purchase (Razorpay and Apple), added immediately, or banked and added at the next purchase if the referrer has no self-managed active licence
- ✅ Fraud controls: no self-referral, one referral per account, no circular referrals, one reward per payment (replay safe), optional per-referrer cap (off until decided)
- ✅ Admin screens: referral totals, referral list and editable programme settings
- ✅ Manual reward adjustment: per referral, an admin grants, changes or cancels the reward (with a reason, audited). Days go on the referrer's active self-managed licence at once, otherwise they are banked for the next purchase. Rewards already on a licence are changed through the licence actions instead.
- ✅ Capture through WhatsApp onboarding (optional code step after the plan is chosen)
- ✅ Share link: the app's share text now carries `<website>/r/<code>`, a page that shows the code with a copy button and the download button (not indexed). The app has no deep-link handling, so the user still types the code in the app.
Not verified: a real payment end to end, and the mobile layout on a device (covered by widget tests only).

### 3.5 Admin panel

**Goal:** an internal web panel to run licences, users and promotions without database access.

**Decided:** the admin panel is a new web app **hosted on Vercel**, talking to the Billing Baba API (the API stays on its current host). Because it is internet-facing and privileged, it needs its own admin authentication and server-side permission checks in the API, not only UI-level hiding.

**In scope**
- **Multi-role access with permissions:** separate admin identities (not customer accounts), roles (e.g. super admin, support, sales/marketing, finance) with granular permissions, audit log of admin actions.
- **User and business statistics:** signups, active users/businesses, plan distribution, revenue, trial/paid conversion, activity trends.
- **Licence management:** view/search accounts and subscriptions, activate/extend/revoke licences, expiry tracking, upcoming-expiry list, renewal alerts (e.g. email/WhatsApp reminders to customers and internal alerts).
- Management screens for coupons and referral rewards (3.1, 3.4).

**Out of scope (for now):** customer-data editing and any access to customers' business transactions; admins see aggregates and account/licence info only.

**Today:** no admin panel or admin identity. Subscriptions, plans and payments tables already exist; owner/manager/staff roles exist only inside customer businesses.

**Status: ✅ Done** (`apps/admin`, API `/api/v1/admin/*`, see [admin-panel.md](./admin-panel.md)).
- ✅ Separate admin identities, roles with granular permissions, custom roles, audit log, sign out everywhere
- ✅ Statistics: signups, active accounts, plan distribution, revenue, free to paid conversion, trends, AI usage and cost
- ✅ Account search and detail; licence activate, extend and revoke; expiring and recently expired list
- ✅ Renewal outreach: contact log, coupon offer message, follow-ups, CSV export, usage counts
- ✅ Coupon management and reporting (3.1)
- ✅ Email + password sign-in with show/hide toggles; self-service "forgot password" by email (one-time 30-minute links, 3 per hour, audited; needs `RESEND_API_KEY`, `EMAIL_FROM`, `ADMIN_PANEL_URL`)
- Changed decision: **2FA removed** (migration 0107, `ADMIN_REQUIRE_2FA` dropped)
- ✅ Renewal reminders: a WhatsApp reminder button on the expiry list (approved template `TWILIO_CONTENT_SID_RENEWAL_REMINDER`, at most one per customer per day, logged as a contact), and automatic reminders set in the admin panel (Licence expiry page): on/off, which days before expiry (default 7, 3, 1) and the earliest India hour (default 10:00). Checked hourly; skips Apple plans and anyone already reminded that day; logged as "Automatic"; every change audited. Off by default (table `renewal_reminder_settings`, migration 0111; needs `outreach.send`).
- ✅ Referral screens (3.4)
Deployment: production database migrated (through 0105 when last checked; 0107 and 0108 are newer) and the first super admin created; all admin API endpoints, including outreach, usage, AI cost and richer roles, are live on production. The admin web app is live on Vercel at admin-billingbaba.vercel.app (deployed with the Vercel CLI), and migrations through 0111 have run.

### 3.6 Improved offline capability

**Goal:** the app must work fully even if it hasn't been opened for several days (2–3+), including cold start with no network.

**In scope**
- Define and guarantee offline behaviour after multi-day inactivity: app opens, user stays signed in, billing/inventory/parties/payments/reports usable locally.
- Auth: session survives expired access tokens while offline; refresh happens when connectivity returns, without forcing a logout.
- Licence: **partly in place already.** The client caches the last server-verified licence and uses it on an offline cold start, until the plan's own expiry date (`account_entitlements_provider.dart`). What is missing is a defined policy: (a) no maximum staleness, so a licence revoked or refunded server-side keeps working offline until its expiry date; (b) no explicit grace window after expiry; (c) the licence gate starts as *unlicensed* on every cold start until the cache/server answers, so edits can be blocked briefly. Phase 2 defines the policy (e.g. maximum days offline before re-verification, grace after expiry) and removes the cold-start gap.
- Sync resumes cleanly on reconnect (queued changes, conflicts, numbering) with clear sync-status indication.
- Features that need the network (e.g. AI, WhatsApp, payments, PDF-by-link sharing) degrade gracefully with clear messaging.
- Test matrix covering "closed for N days", airplane-mode cold start, token/licence expiry while offline.

**Today:** local-first sync with cached entitlements exists; access tokens last 15 minutes and refresh tokens 30 days. Remaining gaps are to be confirmed in the technical review (e.g. gate defaults on cold start, behaviour of server-dependent screens).

**Status: ✅ Done; tested on macOS, Windows testing in progress** (merged to `develop`; design design in [superpowers/specs/2026-12-05-offline-licence-policy-design.md](./superpowers/specs/2026-12-05-offline-licence-policy-design.md), setup and test guide in [offline-licence.md](./offline-licence.md)).
- ✅ Stays signed in when opened offline with an expired access token; only a server rejection signs out.
- ✅ Server-signed licence (Ed25519, `licence_token` on `/auth/me`); the app detects any change to it. The old unsigned saved plan is no longer trusted.
- ✅ Rules for every account: full use for 14 days after the last online check, "connect soon" warning on days 15–17, read-only from day 18. Read-only the moment the plan end date passes (online or offline, no grace). Read-only if the device clock is moved back.
- ✅ The stored licence is applied before the first screen, so there is no "unlicensed" flash on cold start. Re-checked every minute while open, and the licence is checked again as soon as the network returns.
- ✅ Banners, a "Can't save right now" dialog with Retry, and "You're offline" messages on Drive, Plans & Pricing, Refer & Earn and WhatsApp number linking. Offline read-only never shows the demo business or "Subscribe".
- ✅ Key pair generated; the app carries public key `lk-20261205`, and the matching private key is set on the production API (checked 2026-12-10).
- ✅ When opened offline, the app reopens the last company.
- Changed decision (product owner, 2026-12-05): no grace after the plan end date. The 3 days apply only to being offline too long. Applies to all accounts, old and new.
Not verified: the device matrix on Windows.

### 3.7 Backup to computer

**Goal:** let users save a backup file to their computer (and restore from it).

**In scope**
- "Backup to computer" action on desktop (mobile keeps its existing manual export) writing the `.biba` backup to a user-chosen location/folder.
- Optional scheduled/automatic backups to a chosen folder on desktop; retention (keep last N).
- Restore from a chosen file with validation and clear warnings.
- Backups exclude auth tokens. No encryption in Phase 2.

**Today:** a `.biba` export/import, restore UI and auto-backup service already exist (`features/backup`). Scope here is exposing local-folder destination and scheduling/retention, not building backup from scratch.

**Status: ✅ Done; tested on macOS, Windows testing in progress.**
- ✅ Manual backup on desktop opens a save dialog, so the user picks where the `.biba` file goes.
- ✅ Automatic backup: daily, or after 50 changes, with a retry after 15 minutes; keeps the last 5 files.
- ✅ Restore from a chosen `.biba` file, validated against its manifest before the database is replaced.
- ✅ Automatic backups go to a folder the user chooses on desktop (with macOS folder permission kept); redesigned Backup & Restore page in desktop settings.
- ✅ Restore is applied on the next app start instead of swapping the live database.
Not verified: auth tokens are excluded from the backup file.

### 3.8 Import from Tally, Vyapar and Busy

**Goal:** a business owner who has used another billing or accounting package can bring their existing data into Billing Baba and start working without re-typing anything. This removes the biggest barrier for switchers and supports WhatsApp and in-app onboarding.

**Status: ✅ Done; tested on macOS, Windows testing in progress.** One Import hub for other apps, parties and items: Vyapar backup (parties, items and history, with party balances and state), Tally and BUSY imports. The proposal below is kept for reference.

**In scope (proposed)**
- **Import sources:** Tally (Tally Prime / ERP 9 exports), Vyapar and Busy. Each source gets its own reader that turns the export file into one common Billing Baba import format; the rest of the pipeline is shared.
- **Data imported** (in priority order):
  1. **Parties:** customers and suppliers with contact details, GSTIN, addresses and opening balances.
  2. **Items:** name, unit, HSN/SAC, GST rate, sale and purchase price, opening stock.
  3. **Opening balances:** party receivables/payables and stock values as at a chosen start date, so books begin correctly.
  4. **Transaction history (to confirm):** past sales and purchase invoices, payments received and made, expenses, for reference and reports. Whether to import full history or only a recent period (for example the current financial year) is open.
- **Guided flow (desktop first, mobile later):** choose source software → upload the export file → map or confirm columns → **preview** with counts (new, matched, skipped, errors) → import → downloadable report of anything skipped or failed.
- **Validation and safety:** GSTIN, phone and HSN checks reusing existing validators; duplicate detection against data already in the business (match on GSTIN, phone, or name plus state) with a choice to skip, merge or create new; nothing is written until the user confirms the preview; the import runs as a single batch that can be **undone** as a whole immediately afterwards.
- **Fits the existing architecture:** imported records are created through the normal services so numbering, ledgers, stock and tax rules stay in one place (no parallel calculation path), work offline-first, and sync to the user's other devices. Large files are processed in chunks with progress shown.
- **Licensing and roles:** available to the business owner (to confirm: also manager), subject to the account's licence like other writes.
- **Guidance:** short in-app help for each software explaining how to export from it, with screenshots, and a downloadable sample/template for anything we cannot read directly (Excel/CSV).

**Out of scope (for now)**
- Live or continuous sync with the other software; this is a one-time migration.
- Importing attachments, images, users and permissions, or software-specific features with no Billing Baba equivalent (for example Tally's cost centres and multi-currency).
- Reverse export from Billing Baba into those packages.

**Open questions to confirm**
1. Which file formats we commit to per product (for example Tally XML and Excel exports; Vyapar and Busy Excel/CSV exports or backup files). A sample export from a real user of each is needed before building the readers.
2. How much transaction history to import and from which date.
3. Whether the import is also offered through the WhatsApp onboarding flow (upload a file in chat) or in-app only.
4. How duplicates should default (skip, merge or ask) and whether an admin-side tool should help support import problems (error report visible to staff, not customer data).

**Today:** no import exists. A repository-level `vyapar-items.json` and the master item library hint at earlier item-import work, and a party-contact import was removed earlier; neither covers this scope.

---

## 4. Cross-cutting requirements

- **Security & privacy:** data isolation per business, role-based access, audit logs, secure handling of uploaded documents, privacy policy/terms updates (AI, WhatsApp, referrals).
- **Single source of truth:** the existing database and business logic remain authoritative; no parallel calculation paths.
- **Licensing consistency:** every new capability respects subscription state.
- **Observability & cost control:** usage tracking and limits for AI and WhatsApp messaging.
- **Localisation:** English, Hindi, Hinglish for AI/WhatsApp user-facing content.
- **Compliance:** GST invoicing rules unchanged; DPDP considerations for stored documents and conversations.

## 5. Dependencies between features

- Admin panel underpins coupons, referrals and licence management → **needed before** those can be operated without developer help.
- Referral rewards may use coupon/licence-extension mechanisms → design together.
- WhatsApp integration is the delivery channel for Billing Baba AI and onboarding; Storage Drive needs a product definition first.
- Offline improvements affect licensing/auth, which coupons/referrals/admin licence actions also touch.
- Import (3.8) writes through the normal sales, purchase, party and inventory services and relies on sync; it should land after those are stable, and can be offered inside the WhatsApp/in-app onboarding flow.

## 6. Out of scope for Phase 2

- Payments/transactions executed directly by AI without confirmation.
- Third-party marketplace features, Karma Score (per earlier architecture non-goals).
- Public API for third parties.
- Web version of the full billing app.

## 7. Open questions for decision

**Decided**
- Coupons: Razorpay only; created and managed from the admin panel.
- Storage Drive: the team defines quotas and scope in a separate spike.
- Admin panel: new web app hosted on Vercel; admins log in with **email + password** (own credential store with email reset and lockout; 2FA was removed on 2026-12-06). Admins see **aggregates and account/licence information only**, not customers' invoices or parties.
- Offline licence policy: a device may stay offline up to **14 days** before it must re-verify its licence, plus a **3-day warning period**; from day 18 the app is read-only until it reconnects. When the plan end date passes the app is read-only at once, online or offline (no grace; updated 2026-12-05). Applies to all accounts. The licence is signed by the server so it cannot be edited on the device.
- WhatsApp: **stay on Twilio** for Phase 2 (no migration to Meta Cloud API now). The provider interface stays abstract so a later move remains possible. Twilio-specific work: inbound webhook, media fetch, interactive replies via the Content API, delivery-status callbacks instead of the current blocking poll.
- Backup to computer: **desktop only, no encryption**. Mobile keeps its existing manual export.

**Also decided**
- Referral reward: **30 extra licence days** for the referrer.
- AI assistant: **unlimited for all paid users**; not available to free users. Full onboarding and plan purchase through WhatsApp is available to everyone.

**Also decided (latest)**
- Coupons: percentage-based only, created by admins, with per-coupon checkout and revenue tracking.
- Referral: referred user gets no benefit; reward only after the first paid purchase.
- AI assistant: owner only.

**Still open**
1. **Referral cap:** maximum total reward days per referrer (setting exists in the admin panel, off). A referrer with no active licence already gets the days banked for their next purchase.
2. **Success metrics** for each feature (e.g. WhatsApp-onboarded signups, referral conversion, plan purchases through WhatsApp, AI task success rate).

## 8. Next step

Review and agree this scope (resolve the open questions), then produce the Phase 2 implementation plan: sequencing, architecture, data changes, risks and estimates.
