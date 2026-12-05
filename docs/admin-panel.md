# Admin panel and coupons: setup and operations

Covers Phase 2 features 3.1 (coupon codes at checkout) and 3.5 (admin panel). Code lives in:

| Area | Path |
|------|------|
| Coupon rules, validation, redemption | `apps/api/src/modules/coupons`, hooks in `apps/api/src/modules/subscription` |
| Admin API (`/api/v1/admin/*`) | `apps/api/src/modules/admin` |
| Migrations | `apps/api/drizzle/migrations/0101_coupons.sql`, `0102_admin_panel.sql` |
| Admin web app (Next.js + shadcn/ui) | `apps/admin` |
| Coupon field in the app | `apps/client/lib/features/subscription` |

## 1. Deploying it

1. **Migrations.** Apply `0101_coupons` and `0102_admin_panel` with the usual `bun run db:migrate` against staging first. They are additive (new tables, four nullable columns on `subscription_payments`, four seeded built-in roles). Not applied to production by this change.
2. **API environment** (Railway):

   | Variable | Purpose |
   |----------|---------|
   | `ADMIN_JWT_SECRET` | Signs admin sessions and seals 2FA secrets. 32+ chars, **different from `JWT_SECRET`**. Without it every admin route answers `503`. |
   | `ADMIN_REQUIRE_2FA` | `true` forces authenticator-app 2FA at sign-in. **Currently off by default** (temporarily disabled); the enrolment and verification code is still in place. |

   Rotating `ADMIN_JWT_SECRET` signs everyone out **and** invalidates enrolled 2FA secrets (they are encrypted with a key derived from it). Reset 2FA for admins afterwards.
3. **First super admin** (once per environment, from `apps/api`, with `DATABASE_URL` set):

   ```bash
   ADMIN_BOOTSTRAP_EMAIL=you@billingbaba.com \
   ADMIN_BOOTSTRAP_PASSWORD='<a strong temporary password>' \
   bun run admin:bootstrap
   ```

   The password is read from the environment only, never printed or stored in a file. It needs 12+ characters with three of: lowercase, uppercase, digits, symbols. The script does nothing if the email already exists. At first sign-in the admin must choose a new password (and, if `ADMIN_REQUIRE_2FA=true`, scan a QR code into an authenticator app).
4. **Admin web app on Vercel.**
   - Import the repo, **Root Directory: `apps/admin`**, Framework: Next.js (`apps/admin/vercel.json` sets bun install/build).
   - Environment variable: `ADMIN_API_BASE_URL` = API root including the prefix, e.g. `https://<api-host>/api/v1`. Server-side only; the browser never calls the API directly, so no CORS change is needed.
   - Give it its own domain (e.g. `admin.billingbaba.com`). Consider Vercel Deployment Protection or an IP allow-list in front as a second layer.
5. **Local development**: `cp apps/admin/.env.example apps/admin/.env.local`, run the API, then `cd apps/admin && bun run dev`.

## 2. How admin access works

- Admins are rows in `admin_users` (separate from customer `accounts`), with scrypt-hashed passwords, optional-by-env TOTP 2FA, 5-attempt/15-minute lockout, and sessions signed with `ADMIN_JWT_SECRET` (30-minute tokens, silently refreshed up to 8 hours after sign-in).
- The Next.js server keeps the token in an httpOnly, SameSite=Strict cookie. **Every admin API route re-checks the admin and the required permission against the database**, so deactivating an admin, changing a role or resetting a password takes effect on the next request.
- Roles are rows in `admin_roles`. Built-in: `super_admin` (everything), `support`, `sales_marketing`, `finance`. Built-ins are read-only; super admins can create custom roles. A non-super admin can never grant permissions they do not hold or touch a super admin, and the last active super admin cannot be removed.
- Permissions: `dashboard.view`, `revenue.view`, `accounts.view`, `subscriptions.view`, `payments.view`, `licences.view|activate|extend|revoke`, `coupons.view|manage`, `outreach.view|log|export`, `admins.view|manage`, `roles.manage`, `audit.view`. The role editor explains each one in plain language.
- Built-in roles: Super admin (owner/CEO), Sales & marketing (contact customers, offer coupons, export), Support, Finance. Staff management: add/edit admins (contact number and "assigned to" note, searchable), generate temporary passwords, reset password/2FA, **sign out everywhere**, per-admin activity view, delete unused custom roles.
- **Audit log** (`admin_audit_logs`, append-only, no write route): sign-ins and failures, 2FA changes, every licence action, coupon create/update/activate/deactivate, admin/role changes, and viewing an account's details. Each row has admin, action, target, summary, before/after, IP and time.
- Admins see **aggregates and account/licence info only**. The account page shows contact details, language/timezone, total paid and coupon savings, last active and signed-in sessions, devices (name, platform, app version, last sync), invoice usage counts, and per business: type, state, GST registered yes/no (never the GSTIN), team size and invoice count, plus payments, licence history and outreach history. No invoices, parties or stock, and no editing of customer data.

## 3. Renewal outreach (Licence expiry)

The **Licence expiry** page is the sales team's worklist: licences ending in the next 7-90 days (or lapsed in the last 7-90). Per customer, **Contact** opens one dialog to call (tel: link) or WhatsApp (wa.me link with a ready message), optionally **offer a live coupon** (the message updates with the code and percentage), then **log** channel, outcome, note and a follow-up date. Every contact is kept as history (who, when, what, coupon offered) and shown on the list (last contact and follow-up due) and on the account page.

- **Usage:** each row (and the Contact dialog) shows how many finalised sales invoices the customer issued in the last 30 days, last 12 months, this licence period and lifetime, plus the last invoice date, so reps can tell an active customer from a dormant one. These are **counts only** (tax invoices, bills of supply, normal invoices and POS sales across businesses they own; not estimates, orders, challans, drafts or cancelled documents). No amounts, parties or items are read.
- Filters: window, days, contact status (never / contacted / follow-up due), search. There is no customer assignment: everyone with access works the same list (the contact history shows who spoke to whom).
- **Export CSV** downloads the current filtered list (name, phone, email, expiry, days left, the five usage counts, contact count, last contact, outcome, coupon offered, follow-up, last note), capped at 5,000 rows. Formula-looking cells are neutralised, and every export is written to the audit log with its filters and row count.
- Table `renewal_contacts` (migration `0104`). Contacts are append-only from the UI. No messages are sent automatically; reminder sending is still a separate feature.

## 4. AI usage and cost

Permission `ai.view` (super admin and finance by default). Reads the `ai_usage` table (messages, LLM calls, input/output tokens per account per day); it never reads what customers asked.

- **Dashboard → Billing Baba AI:** messages, customers using it, estimated cost, cost per active customer and per message over a period chosen in the AI section itself (7 days, 30 days, 90 days, 6 months, 1 year or all time, independent of the dashboard's range; the chart is daily up to 90 days, weekly up to a year, monthly beyond), a chart, split by licensed now vs licence since lapsed (only licensed owners can use the AI; the assistant enforces this, so lapsed customers used it while licensed), and the 10 heaviest users. With `revenue.view` it also shows each user's plan price per month and AI cost as a share of it.
- **Accounts:** an "AI · 30d" column, and on each account a card with 30-day, 90-day and lifetime messages, tokens and cost, a 30-day chart, and cost versus the plan's monthly price.
- **The cost is an estimate, not a bill.** Tokens are priced at the primary model's list price (`GEMINI_MODEL`, default `gemini-flash-latest`: US$0.30 per million input and US$2.50 per million output tokens; lite: 0.10/0.40) times a USD to INR rate (default 85). Because usage is stored per account per day and not per model, calls that fell back to the lite model are priced as flash, so real cost is somewhat lower. **Check the default prices against Google's current price list** and override on the API with `AI_COST_INPUT_USD_PER_MTOK`, `AI_COST_OUTPUT_USD_PER_MTOK` and `AI_USD_INR`. The screens print the model and rates used.
- "Plan per month" is the plan price scaled to 30 days (price x 30 / duration days) for the account's active subscription.

## 5. Coupons (Razorpay checkout only)

- **Percentage only**, 0 to 100 exclusive, optional rupee cap. (Scope doc 3.1 decided "no flat coupons"; the `discount_type` column is there for later.) Codes are case-insensitive; stored upper-case.
- Rules checked server-side: active, valid-from/to, total usage limit, per-account limit, applicable plans (empty = all). Payable never drops below ₹1.
- `POST /api/v1/subscription/coupons/validate {planId, code}` returns `valid:true` with original/discount/payable amounts, or `valid:false` with a reason and message. `POST /subscription/create-order` accepts an optional `couponCode`, re-validates, and creates the Razorpay order for the **discounted** amount. `subscription_payments.amount` is what is charged; `original_amount`, `discount_amount`, `coupon_code` are stored alongside.
- Amounts are on the same GST-inclusive basis as the catalogue price, so a % discount on the price equals the same % on the taxable base.
- A redemption row (`coupon_redemptions`) is written **in the same transaction that marks the payment paid**, unique on payment id: abandoned checkouts never consume a coupon and webhook/verify replays or races cannot double count. Counting limits at order time can be exceeded by a few concurrent in-flight checkouts; the customer who already paid is never refused.
- Admin reporting per coupon: checkouts started (orders created with the coupon), checkouts paid, discount given, revenue, and the purchase list.
- Changing a coupon's code is blocked once any customer started a checkout with it.

## 6. What is not included / follow-ups

- Renewal **reminder sending** and referral reward screens (separate features). The licence-expiry list is read-only.
- WhatsApp onboarding purchase step lives on `feat/billing-baba-ai`: it should call `SubscriptionService.createOrder({ accountId, planId, couponCode })` (or `CouponService.resolveOrThrow`) so it gets the same rules. Not wired here to avoid touching that branch.
- No self-service password reset email for admins (a super admin resets passwords and 2FA). No per-IP rate limiting beyond account lockout.
- Apple in-app purchases are not discounted.

## 7. Tests

```bash
cd apps/api
bun test tests/unit/coupons tests/unit/admin              # no database needed
TEST_DATABASE_URL=postgres://… bun test tests/integration/coupons.integration.test.ts tests/integration/admin.integration.test.ts
cd ../admin && bun run build
```

The integration tests need a **scratch** database with all migrations applied; they insert coupons and admins, so never point them at a shared or production database.
