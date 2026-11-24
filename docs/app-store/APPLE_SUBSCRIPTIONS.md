# Apple subscriptions (StoreKit 2) — setup, env and TestFlight checks

## Payment model
| Platform | Subscription billing |
|---|---|
| iOS | Apple In-App Purchase (StoreKit 2, auto-renewing) |
| Android, Windows, macOS | Razorpay (unchanged) |

One backend entitlement per **account** (`accounts.current_plan / plan_expires_at`, derived from `subscriptions`). `GET /auth/me` and
`GET /subscription/account/entitlements` now include `provider` (`apple` | `razorpay`), `autoRenews`, `environment`, `providerStatus`.

**Conflict policy:** while a plan is active on one provider the other cannot be bought (`PROVIDER_CONFLICT`, 409; iOS checks
`GET /subscription/apple/eligibility` before charging). Apple plans cannot be cancelled through the Razorpay `/cancel` endpoint.
Android/desktop show "managed through Apple"; iOS shows "active through another payment method — renew after it expires".

## Backend endpoints
- `POST /api/v1/subscription/apple/verify` `{signedTransaction}` (auth) — verifies JWS server-side, binds `originalTransactionId` to the account.
- `POST /api/v1/subscription/apple/restore` `{signedTransactions[]}` (auth).
- `GET  /api/v1/subscription/apple/eligibility` (auth).
- `POST /api/v1/subscription/apple/notifications` (public) — App Store Server Notifications V2; deduped on `notificationUUID`.

## Database
Migration `0080_apple_subscriptions.sql`: provider columns on `subscriptions` / `subscription_payments` (`razorpay_order_id` now nullable),
new `subscription_provider_events`. **Not yet applied to any shared database** — run `bun run db:migrate` after review.

## Environment variables (API)
| Var | Purpose |
|---|---|
| `APPLE_BUNDLE_ID` | `com.billingbaba.app`. Apple billing stays off while unset |
| `APPLE_APP_APPLE_ID` | Numeric Apple ID of the app (required to verify Production transactions) |
| `APPLE_PRODUCT_PLAN_MAP` | JSON `{ "<productId>": <durationDays> }`, e.g. `{"com.billingbaba.app.pro.1m":30,"com.billingbaba.app.pro.3m":90,"com.billingbaba.app.pro.6m":180,"com.billingbaba.app.pro.1y":365}` — must match App Store Connect exactly |
| `APPLE_IAP_KEY_ID`, `APPLE_IAP_ISSUER_ID`, `APPLE_IAP_PRIVATE_KEY` | Optional App Store Connect API key (all three or none). Server only — never in the app |

The mobile app learns product IDs from `GET /subscription/plans` (`appleProductId`), so there is no product-ID config in the app.

## App Store Connect checklist
1. Agreements, Tax, Banking: **Paid Applications** agreement active.
2. App record `com.billingbaba.app`; copy the numeric Apple ID into `APPLE_APP_APPLE_ID`.
3. Subscription group "Billing Baba Pro" with four auto-renewing products (1 month / 3 months / 6 months / 1 year), IDs = keys of `APPLE_PRODUCT_PLAN_MAP`; set India (and other storefront) prices, localized names/descriptions, review screenshot, review notes.
4. App Store Server Notifications V2 URL (Production **and** Sandbox): `https://<api-host>/api/v1/subscription/apple/notifications`.
5. App Privacy: add Purchases; Terms of Use + Privacy Policy URLs in the app description / metadata.
6. Create Sandbox testers; add internal TestFlight testers.

## Verified here vs. still to verify
Verified on this machine (local Postgres + fake Apple verifier): server verification flow, idempotent transactions, duplicate notifications,
renewal, expiry, refund, grace/billing retry, stale notifications, account binding, provider conflict, Razorpay entitlement compatibility,
account-deletion retention, StoreKit service logic (purchase/pending/cancel/error/restore, finish-after-backend).

**Not verified (needs signing + devices):** signed archive, installation, TestFlight upload, real Sandbox/TestFlight purchases, restore on a device,
real Apple notifications arriving, Android/desktop reflecting an iOS purchase, renewal/expiry on a real clock.
Signed archive currently fails: `No Account for Team "G3DXXLV4PW"` / `No profiles for 'com.billingbaba.app'`.

## TestFlight verification steps
1. Deploy API with migration `0080` and the Apple env vars; set both ASC notification URLs; confirm `GET /subscription/plans` returns `appleProductId` for the 4 plans.
2. In Xcode: sign in to the team, archive `Runner` (Release), upload to TestFlight; install on a real iPhone and an iPad with a Sandbox tester signed in (Settings > App Store > Sandbox Account).
3. Sign in with a test account that has **no** plan → Menu > Plans & Pricing: four options show Apple's localized prices and the renewal/Terms/Privacy disclosure.
4. Subscribe (1 month). Expect: Apple sheet → success → plan active. In the DB: `subscriptions.provider='apple'`, one `subscription_payments` row; `GET /auth/me` → `provider: "apple"`.
5. On Android and a desktop build signed into the same account, pull to refresh / reopen: plan active, "managed through Apple", Razorpay checkout refused.
6. Delete the app, reinstall, sign in → Plans → **Restore Purchases** → plan active again (no second charge).
7. Sandbox renewals are accelerated (1 month ≈ 5 min): confirm `DID_RENEW` events appear in `subscription_provider_events` and `expires_at` moves; stop auto-renew in Settings > Subscriptions → `DID_CHANGE_RENEWAL_STATUS`, then `EXPIRED` and the plan drops to No Plan on all platforms after refresh/resume.
8. Refund test via Sandbox/`REFUND` notification → access removed immediately.
9. Account deletion: Menu > Account > Delete account → login screen; relaunch stays logged out; Apple subscription still must be cancelled in Settings.
10. Offline: airplane mode → plans show a clear error; purchase pending while offline completes after reconnect (unfinished transaction is redelivered).
