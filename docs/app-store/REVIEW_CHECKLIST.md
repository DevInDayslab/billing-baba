# Billing Baba — App Store review checklist (iOS, mobile only)

Status: **NOT yet cleared for submission.** Release build, account deletion and tests pass; the items under
"Remaining blockers" still need action outside the repository.

## What changed (mobile only; desktop behaviour unchanged)

### API (`apps/api`)
- `src/modules/auth/account-purge.ts` (new) + `auth.repository.ts` / `auth.service.ts`: `DELETE /auth/me` now hard-deletes
  the account and everything it owns in **one transaction** (FK-graph driven), then deletes uploaded files. Subscription /
  payment rows are kept without account or business links for tax. Documented in `apps/api/docs/account-deletion.md`.
- `POST /auth/review-login` (`auth.routes/controller/service/schema.ts`, `config/app_config.ts`): App Review access via env
  `REVIEW_LOGIN_PHONE` + `REVIEW_LOGIN_OTP`. Disabled unless both are set. Constant-time OTP check, failed-attempt throttle.
- `ENABLE_DEV_LOGIN` is now forced off when `NODE_ENV=production`.
- Tests: `tests/integration/account-deletion.integration.test.ts`, `tests/unit/auth-review-login.test.ts`.

### Client (`apps/client`)
- Account deletion: shared `DeleteAccountFlow` (type-DELETE confirm, lists what is deleted/retained, progress, retry on network
  failure). Available from **Menu → Account → Delete account** (new Profile "Log out / Delete account" section) and the
  business-list screen. A failed deletion no longer logs the user out; success wipes tokens, caches **and the local database**.
- **iOS subscriptions now use Apple StoreKit 2** (supersedes the earlier "hide purchases" approach, which was removed). Plans, review
  and checkout work on iOS with Apple prices, auto-renew disclosure, Terms/Privacy links and Restore Purchases; Android/Windows/macOS keep
  Razorpay. See `docs/app-store/APPLE_SUBSCRIPTIONS.md` for env vars, App Store Connect setup and TestFlight steps.
- Release hardening (store mobile builds only, `AppConfig.lockedDownRelease`): TLS validation is real (bypass removed), mock OTP,
  offline dev session, dev-login button, developer routes, verbose/diagnostic logging and mock payments are off regardless of the
  bundled `.env`.
- Reviewer login: after a failed OTP the app tries `/auth/review-login` (404/401 for everyone else).
- Camera/photo denial: `pickImageSafely` shows an "Open Settings" dialog (3 pickers use it).
- Removed PII debug log (`party_service`).
- iOS project: `PrivacyInfo.xcprivacy` (registered in Xcode), `ITSAppUsesNonExemptEncryption=false`, clearer usage strings,
  `NSPhotoLibraryAddUsageDescription`, removed unused `UIBackgroundModes=fetch`, `permission_handler` macros in Podfile,
  build number 1.2.9+6.
- Tests: `test/features/auth/account_deletion_test.dart` (4 tests).

### Coming-soon / stub inventory
| Item | Resolution |
|---|---|
| Stock Transfer (`app_route_table.dart`) | mobile redirects to Items |
| Service Reminders, Multi Currency (mobile settings host) | mobile falls back to General settings |
| Mobile Access Denied page | real page with message + Go back |
| Reports "Share with CA" chip | now exports/shares the PDF |
| Developer / diagnostics / component routes | redirect home in store mobile builds |
| Plans & Pricing / payment screens | hidden on iOS (see above) |
| `MobileSettingsPlaceholderBody`, `SettingsPlaceholderScreen`, `mobile_more_options_sheet`, `image_picker_placeholder` | **unreachable dead code, left in place** (no callers; exported by barrels) |
| Desktop-only "coming soon" snackbars (sales, POS, CRM, mock UPI) | not in the mobile app; untouched per scope |

## Verification results
| Check | Result |
|---|---|
| `flutter analyze` | 0 errors (2,7xx pre-existing infos/warnings) |
| `flutter test` | 565 pass / 77 fail — **same 77 fail on the untouched baseline** (license gate blocks offline-sync tests); 4 new tests pass |
| `flutter build ios --release --no-codesign` | OK (65.5 MB); built app contains `PrivacyInfo.xcprivacy`, build 1.2.9 (6), no `UIBackgroundModes` |
| API `tsc --noEmit` (src) | clean |
| API unit tests | 289 pass / 1 fail (`gstin-validator` checksum — fails identically on baseline) |
| API account-deletion integration test | pass (ran against the DB in `apps/api/.env`, throwaway account, see note below) |
| Signed iOS archive / upload | **blocked**: `No Account for Team "G3DXXLV4PW"` and no profile for `com.billingbaba.app` (no signing identity for the team on this Mac) |
| Manual device/simulator flows (OTP login, camera/contacts/photos, offline sync, deletion on device, iPad) | **not done** |

Note: the DB in `apps/api/.env` is a Railway host and appears to be the live database (56 accounts). The deletion test only
created and deleted its own throwaway accounts, and 3 leftovers from failed attempts were purged.

## Risk report
**P0 blockers**
1. **Reviewer account (decision: use `9876543210` / OTP `123456`).** Set `REVIEW_LOGIN_PHONE=9876543210` and `REVIEW_LOGIN_OTP=123456`
   on Railway. Accepted risks: that account holds 8 businesses (e.g. "Saksham Softwares", "Devindays") — if Apple tests account
   deletion, all of it is permanently deleted (take a backup first); and the fixed OTP in the review notes gives anyone who sees it
   access to that data. Rotate/unset `REVIEW_LOGIN_OTP` after review.
2. **Reviewer needs an active plan or can buy one.** With StoreKit the reviewer can subscribe using a Sandbox Apple ID, but the review
   account may also be given a plan in the database; either way describe it in the review notes. In-app products must be "Ready to
   Submit" in App Store Connect and attached to the app version.
3. **Production env.** Railway must have `NODE_ENV=production`, `ENABLE_DEV_LOGIN` unset/false, and `REVIEW_LOGIN_*` set. Deploy this
   API build **before** submitting (the deletion fix and review login are server-side).
4. **Build with a production `.env`** (no dev values bundled) — and sign/archive in Xcode.

**P1 high**
- Privacy policy page must state phone/name/email/contacts/user content collection, retention and deletion; Terms and support pages must exist at
  `/privacy`, `/terms`, `/contact` (links exist in-app: login footer and Menu → Support).
- Contacts import: confirm the privacy answer "Contacts — linked to user" matches reality.
- Test deletion end-to-end on a TestFlight build (staging account).

**P2 medium**
- iPad layouts not visually verified. Simulator pass on iPad recommended.
- Mobile settings still reference a disabled "WhatsApp" redirect; verify it lands on Transaction Messages.
- Dead "coming soon" widgets remain unreachable in code.

**P3 low**
- 15 files reformatted by `dart format` (whitespace only) in `lib/core/{constants,database,network,providers,routing,services,shell,sync,theme}`; safe to
  revert with `git checkout -- <file>` if you prefer a smaller diff.
- 2,7xx analyzer infos pre-exist.

## App Store Connect still required
- App name, subtitle, description, keywords, category (Business / Finance), age rating questionnaire.
- Privacy Policy URL, Support URL (https://billingbaba.com/contact), marketing URL.
- Screenshots: iPhone 6.9" and 6.5", **iPad 13" (app supports iPad)**.
- App Privacy answers (below), export compliance (uses only standard HTTPS: `ITSAppUsesNonExemptEncryption=false` set).
- Pricing: free app with in-app auto-renewing subscriptions; create the four subscription products (IDs = `APPLE_PRODUCT_PLAN_MAP`), set prices, localizations and review screenshot. Terms of Use link in the app description.
- Review contact info + demo account (below).

## App Review Notes (draft)
> Billing Baba is a GST billing and inventory app for small businesses in India. Sign in with a phone number and OTP.
>
> **Demo account:** phone `<REVIEWER_PHONE>`, OTP `<REVIEWER_OTP>` (works without an SMS). The account has an active subscription and sample data.
>
> **Subscriptions:** the iOS app sells "Billing Baba Pro" only through Apple In-App Purchase (auto-renewing subscription, 1/3/6/12
> months). Menu > Plans & Pricing > choose a plan > Subscribe; "Restore Purchases" is on the plans and review screens. The same account
> can also use a plan bought on Android/desktop (those use a different payment method); the iOS app never links to external payments.
>
> **Account deletion:** Menu → Account → Delete account. Type DELETE to confirm; the account, owned businesses and all data are deleted
> immediately. Billing records required for tax are kept without personal details.
>
> **Permissions:** Camera (barcode scanning, item/profile photos), Contacts (optional import of a customer/supplier), Photos (choose images),
> Notifications (optional payment reminders). Each is requested only when the feature is used and the app works if denied.

## Reviewer credentials placeholders
`REVIEWER_PHONE = <dedicated 10-digit number>` · `REVIEWER_OTP = <4–8 digits>` — set the same values as `REVIEW_LOGIN_PHONE` / `REVIEW_LOGIN_OTP` on the API.

## Privacy answers
- **Data collected, linked to user, not used for tracking, purpose App Functionality:** phone number, name, email address, user ID,
  contacts (only when the user imports), other user content (customer, item, invoice and payment data, photos).
- **Tracking:** none (`NSPrivacyTracking=false`, no ad/analytics SDKs found in Podfile.lock).
- **Permissions strings:** see `ios/Runner/Info.plist` (camera, contacts, photo library, photo-library add).
- Third-party SDK privacy manifests (Razorpay, MSG91, etc.) were not individually audited — check the archive's privacy report in Xcode.

## Remaining blockers outside the repository
Deploy API; set Railway env; create reviewer account + plan; host privacy/terms/support pages; App Store Connect record, screenshots, signing
certificates/provisioning; TestFlight run-through of the flows marked "not done" above.
