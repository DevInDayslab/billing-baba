# Offline licence policy and offline sign-in — Design

Date: 2026-12-05 · Scope: Phase 2 §3.6 ([phase-2-scope.md](../../phase-2-scope.md)) · Status: draft for approval

## 1. Intent

A shop must be able to open Billing Baba after days without opening it, with no internet, and keep billing. At the same time a device must not stay licensed forever without ever talking to the server, and nobody should be able to extend that offline time by editing what is stored on the device.

Two problems exist today:

1. **Offline sign-out (bug).** Access tokens last 15 minutes. On a cold start with an expired access token, `AuthService.loadStoredSession` calls `refreshStoredSession`; with no network that returns `null`, so `tryAutoLogin` treats the user as signed out and shows the login screen. `tryAutoLogin` also clears the session on its 8-second `TimeoutException`. So "closed for 2 days, opened offline" today means "signed out".
2. **No offline licence policy.** `AccountEntitlementsNotifier` caches the last `/auth/me` entitlements in plain storage (`StorageKeys.cachedEntitlements`, editable text) and uses them offline until the plan's `expiresAt`, with no limit on how long the device has been offline. On every cold start the state is `null` and `LicenseMutationGate` is closed until the cache or server answers (brief "unlicensed" gap).

## 2. Goals, non-goals, anti-goals

**Goals**
- Offline cold start keeps the user signed in, on the business they last used, with no "unlicensed" flash.
- Offline time is limited: full use for 14 days after the last successful online licence check, a "connect soon" warning on days 15–17, read-only from day 18 until the device checks in again.
- The plan end date is kept inside the signed licence. The moment it passes, the app is read-only, online or offline, with no grace days.
- The stored licence cannot be edited without detection: it is signed by the server.
- Moving the device clock backwards cannot extend offline time or push the plan end date away.
- Screens that need the internet say so clearly when offline.
- The rules apply to every account, old and new, as soon as the user runs the updated app. No exceptions.

**Non-goals**
- Changing the online "plan ended" screen: when the server says the plan has ended, the app shows the existing preview / renew mode (which is also read-only).
- Preventing a modified (patched) app binary from bypassing checks. The server already refuses sync, WhatsApp, payments and Drive without a valid plan.
- In-app AI chat or other new network features.

**Anti-goals (a failure even if everything else works)**
- Any deletion, alteration or hiding of the user's data. Read-only only blocks creating and editing; every record stays visible; queued changes still sync after reconnect.
- Signing a user out because the network is down. Only a definite rejection from the server (401/403 on refresh) signs out.
- Showing the demo/preview business or "Subscribe" messaging to a paying user who is merely offline.
- Locking viewing: a read-only shop must still look up prices, bills and reports.

## 3. Approaches considered

1. **Policy on the device, data in secure storage.** Simple, app-only. Rejected: anyone who reaches the stored data (rooted phone, PC) can set a later date.
2. **Server-signed licence (chosen).** The server signs the licence with a private key; the app holds only the public key and checks the signature. Editing the stored licence breaks the signature and is detected. Costs an API change and a key to manage. Chosen because the product owner requires that nobody can change the stored licence.
3. Licence stored in the app database instead of storage: no benefit over 1; dropped.

## 4. Decided rules (product owner, 2026-12-05)

Let `elapsed` = time since the last successful online licence check (see §5.4 for how it is measured).

| State | Condition (earliest wins) | App behaviour |
|---|---|---|
| Full | `elapsed` < 14 days and plan end date not passed | Normal; no banner |
| Warning | 14 days ≤ `elapsed` < 17 days (days 15, 16, 17) and plan end date not passed | Full use plus "connect soon" banner with days left |
| Read-only | `elapsed` ≥ 17 days (day 18 on), **or** plan end date passed (no grace), **or** clock moved backwards, **or** no valid signed licence on the device | Viewing works; creating/editing blocked with a message saying why and what to do |

- The count restarts at every successful online check. When the device reconnects and the check succeeds, read-only/warning ends immediately (unless the plan has ended).
- **Plan end date, online or offline:** the signed licence carries `expires_at`. The app checks it continuously (on start, on resume and on a timer while running), so read-only starts at the end time even if the app is open and has not talked to the server. Online, the server's answer is authoritative and the existing preview / renew mode applies; offline, the read-only message says "Your plan has ended. Connect to the internet to renew."
- **The 3 grace days exist only for the offline-too-long rule.** There is no grace after the plan end date.
- **Clock tampering (option A), all accounts:** the app keeps the latest time it has seen. If the device clock is earlier than that (beyond a small tolerance), the state is read-only until an online check succeeds.
- **Who it applies to: everyone.** The server setting defaults to all accounts. It remains a setting only as an emergency switch (for example to turn the 14-day limit off for everyone if a problem is found), not to exempt old users.

## 5. Design

### 5.1 Server: signed licence (API)

- `/auth/me` returns a new field `licence_token` next to the existing `entitlements` (which stays unchanged, so older app versions are unaffected).
- `licence_token` is a compact JWS signed with **Ed25519** (`alg: EdDSA`, header `kid`), produced with Node/Bun built-in `crypto` (no new API dependency required).
- Payload:
  - `account_id` — the account the licence belongs to
  - `licensed`, `plan`, `expires_at` (ISO or null)
  - `verified_at` — server time of this check (ISO, from the server clock)
  - `offline_policy` — `{ "enforced": bool, "max_offline_days": 14, "grace_days": 3 }` (`grace_days` applies only to the offline-too-long rule; `enforced` is true for every account unless the emergency switch is off)
  - `iat`
- Config (in `src/config/app_config.ts`, from env):
  - `LICENCE_SIGNING_PRIVATE_KEY` (PEM, Ed25519) and `LICENCE_SIGNING_KEY_ID`.
  - `OFFLINE_POLICY_ENFORCED`: `true` by default (every account). Setting it to `false` is an emergency switch that turns the 14-day limit off for everyone; the plan end date and signature checks stay on regardless.
- If the signing key is not configured, `licence_token` is omitted. The app then follows the server's `entitlements` while online (as today), but has nothing it can trust offline, so offline means read-only. **The key must therefore be live on the production API before the app is released** (see §5.8).
- The numbers 14 and 3 live in the signed payload so the server can change them without an app release; the app treats them as data, not constants.

### 5.2 App: verifying and storing the licence

- The app bundles the public key(s) as a `kid → key` map, so a key can be rotated by shipping the new public key before switching the server.
- Verification: valid Ed25519 signature for a known `kid`, and `account_id` equals the signed-in account (taken from the session JWT). Anything else is treated as "no valid licence".
- Dart side needs an Ed25519 verifier; the app has no crypto package today. Adding one (for example `cryptography`) is expected; the builder picks the package.
- Storage: the token is saved in secure storage (`StorageService.writeSecure`) after each successful `/auth/me`. The old unsigned cache (`StorageKeys.cachedEntitlements`) is **no longer trusted** by the updated app and is deleted on first run. Offline without a valid signed licence means read-only until the first online check (updating the app normally needs internet, so this check usually happens right away).
- At verification time the app also stores `device_time_at_verify` (device clock at that moment). Token and time are saved together as one value, so neither can be replaced on its own; a value in any other shape counts as no licence.

### 5.3 App: policy evaluation

- One pure function, `evaluateOfflineLicence(input, now) → OfflineLicenceState`, with states `full`, `warning(daysLeft, reason)`, `readOnly(reason)`. Reasons: `offlineTooLong`, `planEnded`, `clockMovedBack`, `notVerified`. Fully unit-tested with a table of cases.
- Input: verified token payload, `device_time_at_verify`, latest-seen time, device `now`.
- `offline_policy.enforced == false` (emergency switch): the 14 + 3 day rule is skipped; plan end date, clock and signature checks still apply.

### 5.4 Measuring time

- `elapsed = now − device_time_at_verify` (both device clock), so a device clock that is consistently off from the server does not distort the count.
- Plan end comparisons use `now + (verified_at − device_time_at_verify)`, i.e. server-adjusted time.
- If `device_time_at_verify` and the signed `verified_at` are more than 24 hours apart, the stored time does not belong to this licence (or the clock was far off) → `readOnly(clockMovedBack)` until the next online check.
- **Latest-seen time:** updated on every app start and periodically while running (only moves forward). Kept in two places: secure storage and a small file (`licence_clock.json`) next to the local database file. The database itself is not changed, so no migration and no risk to records. The app uses the later of the two. If `now` is earlier than latest-seen minus a tolerance (proposed 10 minutes, builder's call) → `readOnly(clockMovedBack)`.
- A successful online check resets latest-seen to the current time.

### 5.5 App: cold start without the "unlicensed" gap

- During `tryAutoLogin`, before leaving the splash, read and verify the stored licence and apply the evaluated state to `AccountEntitlementsNotifier` and `LicenseMutationGate`. Then refresh from the server in the background.
- Offline read-only must not call `PreviewSessionService.enterPreviewMode()` (no demo business) and must not show the preview "Subscribe" banner.

### 5.6 App: staying signed in offline (fix for everyone)

- `refreshStoredSession`: on a connectivity error, return an offline session built from the stored tokens and the cached business list (same shape `loadStoredSession` already builds in its connectivity branch), instead of `null`.
- `tryAutoLogin`: a `TimeoutException` or connectivity failure keeps the stored session instead of clearing it.
- Only 401/403 from the refresh endpoint clears credentials (unchanged).
- When connectivity returns, refresh tokens and entitlements once (reuse the existing connectivity provider / `EntitlementLifecycle`), which also lifts read-only.

### 5.7 What the user sees

- **Warning banner** (days 15–17 offline only), shown in the app shell like `PreviewModeBanner`:
  "You've been offline for N days. Connect to the internet within M days to keep billing."
- **Plan ended (offline):** read-only banner "Your plan has ended. Connect to the internet to renew." Online, the existing preview / renew mode.
- **Read-only banner:** "Read-only: connect to the internet to confirm your plan. Your data is safe and you can still view everything."
  Clock reason: "Your device date looks wrong. Connect to the internet to continue billing."
- **Blocked action:** the existing `LicenseRequiredException` path shows the read-only message with a "Retry" that re-checks the licence, instead of the subscribe dialog, when the cause is offline read-only.
- **Network-only screens** (Drive, Plans & Pricing / checkout, Refer & Earn, WhatsApp linking, share-by-link, collaboration invites; builder confirms the list): when offline, show "You're offline. This needs an internet connection." with Retry, instead of a failing request or spinner.
- Wording follows the app's existing short, plain tone; final copy is the builder's call within these meanings.

### 5.8 Rollout

1. Generate the Ed25519 key pair; set the private key and key id on the API; ship the public key in the app.
2. Release the API (adds `licence_token`; harmless to old apps).
3. Release the app.
4. The rules are on for every account from the app release (`OFFLINE_POLICY_ENFORCED` defaults to `true`).

## 6. Test plan

**Automated**
- API: token signing/verification round trip; payload contents; `enforced` from `OFFLINE_POLICY_ENFORCED` (default true, false); no token when key missing.
- App unit: `evaluateOfflineLicence` table (day 0, 13.9, 14, 16.9, 17, 30; plan end 1 minute before / after (read-only at once, online or offline); clock moved back; emergency switch off; invalid signature; wrong account id; unknown `kid`).
- App unit: tampered token (one byte changed) rejected; old unsigned cache ignored and deleted; no token offline → read-only.
- App unit: `refreshStoredSession` keeps the session on connectivity error; clears only on 401/403.
- Widget: banners per state; blocked action message; no demo business seeded in offline read-only.

**Manual matrix (device / desktop)**

| Case | Expected |
|---|---|
| Airplane mode cold start, last check 1 hour ago | Signed in, full use, no flash of preview |
| Last check 5 days ago, offline | Full use |
| Last check 15 days ago, offline | Warning, 3 days left; billing works |
| Last check 18 days ago, offline | Read-only; all data visible; create blocked with connect message |
| Read-only, then reconnect | Licence checked, read-only ends without restart; queued changes sync |
| Plan end date passed 1 minute ago, offline or online, app open | Read-only at once, no grace |
| Plan end passed, online, not renewed | Existing preview mode |
| Device date set back 2 days | Read-only (clock), until online check |
| Stored licence edited | Treated as not verified → read-only when offline |
| Refresh token revoked on server, then online | Signed out (unchanged) |
| Existing user updates the app, opens it online | Signed licence received; rules apply from now |
| Existing user updates the app, opens it offline before any check | Read-only until online |
| Open Drive / Plans offline | "You're offline" message, no error |

## 7. Clarifications after review (2026-12-05)

1. **Staff and collaborators:** the signed licence describes exactly what `/auth/me` `entitlements` already describes (the signed-in account's own plan). How staff are licensed does not change in this work; any change there is a separate decision.
2. **Missing or edited token:** offline with a missing or invalid signed licence always means `readOnly(notVerified)`, for every account. The old unsigned cache is not used by the updated app.
3. **Plan end date:** read-only from the exact end time, online or offline, no grace (product owner, 2026-12-05). Online shows the existing preview / renew mode; offline shows the read-only "plan has ended" message and never seeds the demo business.
4. **Clock moved back:** applies to every account.
5. **What counts as a successful online check:** only a successful `/auth/me` that returns a valid `licence_token`. The app calls it on start, on resume (existing `EntitlementLifecycle`) and when connectivity returns. Other calls (sync, token refresh) do not reset the count.

## 8. Left to the builder

- Exact Dart Ed25519 package and JWS parsing approach.
- Where in the local database the latest-seen value lives (prefer an existing key/value or settings table; any schema change must be additive only).
- Clock tolerance value and how often latest-seen is updated while running.
- Exact list of network-only screens and the shared "offline" widget.
- Final banner copy within the meanings in §5.7.
- How the existing `connectivityStatusProvider` / `ConnectivityMonitor` triggers the reconnect check.
