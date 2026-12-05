# Offline Licence Policy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Keep users signed in offline, and enforce a tamper-proof offline licence: 14 days full use after the last online check, warning on days 15–17, read-only from day 18; read-only the moment the plan ends (online or offline); read-only if the clock is moved back.

**Architecture:** The API signs the account's licence (Ed25519 JWS, `licence_token` on `/auth/me`). The app verifies it with a bundled public key, stores it with the device time of the check and a forward-only "latest seen" time (secure storage + a small file next to the database), and a pure evaluator turns that into `full / warning / readOnly`. The existing `LicenseMutationGate` enforces read-only; new banners and dialogs explain it. The sign-in path keeps the stored session when the network is down.

**Tech Stack:** API: Bun, Fastify, zod, Node `crypto` (Ed25519), `bun test`. App: Flutter, Riverpod, freezed, `cryptography` package (new), `flutter test`.

**Spec:** [docs/superpowers/specs/2026-12-05-offline-licence-policy-design.md](../specs/2026-12-05-offline-licence-policy-design.md)

## Global Constraints

- Offline rule: full while `elapsed < 14 days`; warning while `14 days ≤ elapsed < 17 days`; read-only from `elapsed ≥ 17 days`. `max_offline_days = 14`, `grace_days = 3` come from the signed payload, never app constants.
- Plan end: read-only from the exact `expires_at`, online or offline. No grace.
- Clock moved back beyond 10 minutes tolerance → read-only until an online check succeeds. Applies to every account.
- Applies to every account. `OFFLINE_POLICY_ENFORCED` defaults to `true`; `false` only skips the 14 + 3 rule (emergency switch).
- No valid signed licence on the device + offline → read-only. The old unsigned cache `StorageKeys.cachedEntitlements` is never trusted and is deleted on first run.
- Only a successful `/auth/me` returning a valid `licence_token` resets the count.
- Never delete, alter or hide user data. Offline read-only never calls `PreviewSessionService.enterPreviewMode()` and never shows "Subscribe" copy.
- Only 401/403 from token refresh signs a user out.
- Token: compact JWS, header `{"alg":"EdDSA","typ":"JWT","kid":<id>}`, base64url without padding, signature over `header.payload` ASCII bytes.
- Payload keys exactly: `account_id`, `licensed`, `plan`, `expires_at` (ISO or null), `verified_at` (ISO, server clock), `offline_policy` `{enforced, max_offline_days, grace_days}`, `iat` (seconds).
- API checks: `cd apps/api && bun test tests/unit && bun run typecheck && bun run lint`. App checks: `cd apps/client && flutter analyze && flutter test`.
- Work on branch `feat/offline-licence-policy` from `develop`. Commit per task.

## Review Focus

1. App left open across the plan end time while online → read-only within a minute, then the server refresh moves it to the existing preview/renew mode (test in Task 5).
2. Device reconnects while read-only → licence re-checked automatically and read-only lifted without restarting the app (test in Task 5).
3. Token from another account left on a shared device (different phone signs in) → treated as not verified, never as licensed (test in Task 2).
4. Device whose clock was a few minutes behind the server at check time → no false "clock moved back" and correct plan end time (server-adjusted) (test in Task 3).
5. Cold start offline with an expired access token and a valid licence → lands on the last business, editable, with no preview flash (test in Task 6).

---

### Task 1: API — sign the licence and return it on `/auth/me`

**Files:**
- Create: `apps/api/src/shared/entitlements/licence-token.ts`
- Create: `apps/api/scripts/generate-licence-key.ts`
- Modify: `apps/api/src/config/app_config.ts` (env schema, `AppConfig`, loader)
- Modify: `apps/api/src/modules/auth/auth.types.ts` (`MeResponse.licence_token?: string`)
- Modify: `apps/api/src/modules/auth/auth.service.ts:608-660` (`getMe`)
- Modify: `apps/api/.env.example` (if present) with the three new variables
- Test: `apps/api/tests/unit/entitlements/licence-token.test.ts`

**Interfaces:**
- Produces:
  ```ts
  export type LicenceTokenPayload = {
    account_id: string; licensed: boolean; plan: string;
    expires_at: string | null; verified_at: string;
    offline_policy: { enforced: boolean; max_offline_days: 14; grace_days: 3 };
    iat: number;
  };
  export type LicenceSigningConfig = { privateKeyPem: string; keyId: string; enforced: boolean };
  export function buildLicencePayload(i: { accountId: string; entitlements: AccountEntitlementsResponse; now: Date; enforced: boolean }): LicenceTokenPayload;
  export function signLicenceToken(payload: LicenceTokenPayload, cfg: LicenceSigningConfig): string;
  export function verifyLicenceToken(token: string, publicKeyPem: string): LicenceTokenPayload | null; // tests and tooling only
  ```
- Config: `AppConfig.licenceSigning: LicenceSigningConfig | null` from `LICENCE_SIGNING_PRIVATE_KEY` (PEM, `\n` escapes allowed), `LICENCE_SIGNING_KEY_ID`, `OFFLINE_POLICY_ENFORCED` (boolean, default `true`; parse like `ADMIN_REQUIRE_2FA`). `null` when key or id is missing.

- [ ] **Step 1: Write failing tests** in `licence-token.test.ts` (generate a key pair in the test with `crypto.generateKeyPairSync('ed25519')`):
  - `buildLicencePayload` maps `licensed`, `plan`, `expiresAt`→`expires_at`, sets `verified_at = now.toISOString()`, `iat = floor(now/1000)`, `offline_policy = {enforced, max_offline_days: 14, grace_days: 3}`.
  - `signLicenceToken` → three dot-separated parts; decoded header equals `{alg:'EdDSA',typ:'JWT',kid:'k1'}`; `verifyLicenceToken(token, publicPem)` returns the same payload.
  - Changing one character of the payload part → `verifyLicenceToken` returns `null`.
  - Verifying with a different key pair's public key → `null`.
  - `enforced: false` is carried through unchanged.
- [ ] **Step 2: Run** `cd apps/api && bun test tests/unit/entitlements/licence-token.test.ts` → FAIL (module not found).
- [ ] **Step 3: Implement `licence-token.ts`** with `crypto.sign(null, data, privateKey)` / `crypto.verify(null, …)` and base64url (no padding).
- [ ] **Step 4: Config + `getMe`.** Add the env vars and `licenceSigning`. In `getMe`, when `this.config.licenceSigning` is set, add `licence_token: signLicenceToken(buildLicencePayload({accountId: payload.account_id, entitlements, now: new Date(), enforced}), cfg)`; omit the field otherwise. `scripts/generate-licence-key.ts` prints a new private PEM, public PEM and a suggested key id (`lk-YYYYMMDD`).
- [ ] **Step 5: Run** `bun test tests/unit && bun run typecheck && bun run lint` → PASS.
- [ ] **Step 6: Commit** `feat(api): server-signed licence token on /auth/me`.

### Task 2: App — verify the signed licence

**Files:**
- Modify: `apps/client/pubspec.yaml` (add `cryptography: ^2.7.0` or current stable)
- Create: `apps/client/lib/features/licensing/domain/signed_licence.dart`
- Create: `apps/client/lib/features/licensing/domain/licence_public_keys.dart`
- Test: `apps/client/test/features/licensing/signed_licence_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class SignedLicence {
    final String token; final String accountId; final bool licensed; final String plan;
    final DateTime? expiresAt; final DateTime verifiedAt;
    final bool enforced; final int maxOfflineDays; final int graceDays;
  }
  class SignedLicenceVerifier {
    SignedLicenceVerifier({Map<String, List<int>>? publicKeys}); // kid → raw 32-byte Ed25519 public key; default kLicencePublicKeys
    Future<SignedLicence?> verify(String? token, {required String expectedAccountId});
  }
  const Map<String, List<int>> kLicencePublicKeys; // in licence_public_keys.dart
  ```
- `verify` returns `null` for: null/empty/malformed token, `alg != 'EdDSA'`, unknown `kid`, bad signature, `account_id != expectedAccountId`, missing required payload fields.

- [ ] **Step 1: Write failing tests** (create a key pair with `Ed25519().newKeyPair()` in the test, build tokens with a local helper that signs `header.payload`):
  - valid token → fields parsed (`expiresAt` UTC, `maxOfflineDays == 14`, `graceDays == 3`).
  - one payload byte changed → `null`.
  - unknown `kid` → `null`.
  - `account_id` `'acc-2'` with `expectedAccountId: 'acc-1'` → `null` (Review Focus 3).
  - header `alg: 'none'` → `null`.
  - `expires_at: null` → `expiresAt == null`, still valid.
- [ ] **Step 2: Run** `flutter test test/features/licensing/signed_licence_test.dart` → FAIL.
- [ ] **Step 3: Implement** with `cryptography`'s `Ed25519().verify(...)`. `kLicencePublicKeys` holds the production key id → raw bytes (extract raw 32 bytes from the PEM produced in Task 1; add a short comment on how to add a rotated key).
- [ ] **Step 4: Run** the test → PASS; `flutter analyze` clean.
- [ ] **Step 5: Commit** `feat(client): verify server-signed licence`.

### Task 3: App — offline licence evaluator

**Files:**
- Create: `apps/client/lib/features/licensing/domain/offline_licence_policy.dart`
- Test: `apps/client/test/features/licensing/offline_licence_policy_test.dart`

**Interfaces:**
- Consumes: `SignedLicence` (Task 2).
- Produces:
  ```dart
  enum ReadOnlyReason { offlineTooLong, planEnded, clockMovedBack, notVerified }
  sealed class OfflineLicenceState { const OfflineLicenceState(); }
  class LicenceFull extends OfflineLicenceState { const LicenceFull(); }
  class LicenceWarning extends OfflineLicenceState { const LicenceWarning({required this.daysOffline, required this.daysLeft}); final int daysOffline; final int daysLeft; }
  class LicenceReadOnly extends OfflineLicenceState { const LicenceReadOnly(this.reason); final ReadOnlyReason reason; }

  const kClockTolerance = Duration(minutes: 10);
  OfflineLicenceState evaluateOfflineLicence({
    required SignedLicence? licence, required DateTime? deviceTimeAtVerify,
    required DateTime? latestSeen, required DateTime now,
  });
  ```
- Rules, in this order: (1) `licence` or `deviceTimeAtVerify` null → `notVerified`. (2) `now` earlier than `latestSeen − kClockTolerance` or earlier than `deviceTimeAtVerify − kClockTolerance` → `clockMovedBack`. (3) `!licence.licensed`, or `expiresAt != null` and `serverNow ≥ expiresAt` where `serverNow = now + (verifiedAt − deviceTimeAtVerify)` → `planEnded`. (4) if `enforced`: `elapsed = now − deviceTimeAtVerify`; `elapsed ≥ (max+grace) days` → `offlineTooLong`; `elapsed ≥ max days` → `LicenceWarning(daysOffline: elapsed.inDays, daysLeft: ceil((max+grace)days − elapsed) in days)`. (5) otherwise `LicenceFull`.

- [ ] **Step 1: Write failing table tests** (licence verified at `T`, device clock equal to server unless stated):
  - elapsed 0 h, 13 d 23 h → `LicenceFull`.
  - elapsed exactly 14 d → `LicenceWarning(daysOffline: 14, daysLeft: 3)`; 16 d 12 h → `daysLeft: 1`.
  - elapsed exactly 17 d, 30 d → `ReadOnly(offlineTooLong)`.
  - `enforced: false`, elapsed 30 d, plan valid → `LicenceFull`.
  - `expiresAt = T+2d`, now `T+2d−1min` → `LicenceFull`; now `T+2d+1min` → `ReadOnly(planEnded)` (no grace).
  - `licensed: false` → `ReadOnly(planEnded)`.
  - `latestSeen = T+5d`, now `T+3d` → `ReadOnly(clockMovedBack)`; now `T+5d−5min` → not clock (tolerance).
  - Device clock 5 min behind server at check (`deviceTimeAtVerify = T−5min`, `verifiedAt = T`), `expiresAt = T+1d`: at device `T+1d−6min` → `LicenceFull`; at device `T+1d−4min` → `planEnded` (Review Focus 4).
  - `licence: null` → `ReadOnly(notVerified)`.
- [ ] **Step 2: Run** `flutter test test/features/licensing/offline_licence_policy_test.dart` → FAIL.
- [ ] **Step 3: Implement** `evaluateOfflineLicence` per the rules.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(client): offline licence evaluator`.

### Task 4: App — licence store (token, check time, latest-seen)

**Files:**
- Create: `apps/client/lib/features/licensing/data/licence_store.dart`
- Modify: `apps/client/lib/core/constants/storage_keys.dart` (add `signedLicenceToken = 'signed_licence_token'`, `licenceDeviceTimeAtVerify = 'licence_device_time_at_verify'`, `licenceLatestSeen = 'licence_latest_seen'`)
- Test: `apps/client/test/features/licensing/licence_store_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class StoredLicence { final String? token; final DateTime? deviceTimeAtVerify; final DateTime? latestSeen; }
  abstract class LicenceClockFile { Future<DateTime?> read(); Future<void> write(DateTime t); }
  class LicenceStore {
    LicenceStore({required StorageService storage, required LicenceClockFile clockFile, DateTime Function()? clock});
    Future<StoredLicence> load();                 // latestSeen = later of secure-storage and file values
    Future<void> saveVerified(String token);       // token + deviceTimeAtVerify = now + latestSeen reset to now (both places)
    Future<void> touchLatestSeen();               // writes max(current latestSeen, now) to both places; never moves backwards
    Future<void> clear();                          // on logout / account switch
    Future<void> deleteLegacyUnsignedCache();      // removes StorageKeys.cachedEntitlements
  }
  final licenceStoreProvider = FutureProvider<LicenceStore>(...);
  ```
- Second location: a JSON file `licence_clock.json` in the directory returned by `DriftDatabasePaths.resolveDatabaseDirectory()` (a file beside the database, not a table; no schema change). `FileLicenceClockFile` implements `LicenceClockFile`.

- [ ] **Step 1: Write failing tests** with a fake `StorageService` (or `SharedPreferences.setMockInitialValues` + fake secure storage, following existing client tests) and an in-memory `LicenceClockFile`:
  - `saveVerified` then `load` → token, `deviceTimeAtVerify == now`, `latestSeen == now`.
  - `touchLatestSeen` with clock earlier than stored → value unchanged.
  - secure storage `latestSeen = T+1d`, file `T+3d` → `load().latestSeen == T+3d`; reverse → `T+3d`.
  - secure value deleted, file kept → file value used.
  - `deleteLegacyUnsignedCache` removes `cached_entitlements`.
- [ ] **Step 2: Run** `flutter test test/features/licensing/licence_store_test.dart` → FAIL.
- [ ] **Step 3: Implement** `LicenceStore` and `FileLicenceClockFile` (ISO-8601 UTC strings; file I/O errors are swallowed and treated as "no value").
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat(client): licence store with forward-only clock`.

### Task 5: App — wire the policy into entitlements, gate and lifecycle

**Files:**
- Modify: `apps/client/lib/features/auth/models/auth_session.dart` (`MeResponse`: `@JsonKey(name: 'licence_token') String? licenceToken`; run `dart run build_runner build --delete-conflicting-outputs`)
- Modify: `apps/client/lib/features/licensing/application/account_entitlements_provider.dart`
- Modify: `apps/client/lib/features/licensing/domain/license_mutation_gate.dart`
- Modify: `apps/client/lib/features/licensing/presentation/entitlement_lifecycle.dart`
- Test: `apps/client/test/features/licensing/account_entitlements_offline_test.dart`

**Interfaces:**
- Consumes: Tasks 2–4.
- Produces:
  ```dart
  final offlineLicenceStateProvider = NotifierProvider<OfflineLicenceStateNotifier, OfflineLicenceState>(...); // initial LicenceFull; set(state)
  // AccountEntitlementsNotifier:
  Future<void> restoreFromDevice({required String accountId}); // cold start; no network call; evaluates first, then touchLatestSeen()
  Future<AccountEntitlements> refresh();                        // existing, new behaviour below
  Future<void> reevaluate();                                    // timer / resume; no network call
  // LicenseMutationGate:
  ReadOnlyReason? get offlineReadOnlyReason; void setOfflineReadOnly(ReadOnlyReason? reason);
  ```
- `refresh()` behaviour:
  - `/me` OK with valid token → `saveVerified(token)`, `deleteLegacyUnsignedCache()`, `offlineLicenceState = LicenceFull`, gate reason cleared, apply server entitlements (preview if not licensed, as today).
  - `/me` OK, no token (server key missing) → apply server entitlements as today; do not touch the store.
  - `/me` connectivity failure → `load()` store, verify token with `expectedAccountId = JwtUtils.accountId(accessToken)`, evaluate, apply (below).
  - `/me` 401 → unchanged (auth flow handles it).
- Applying an offline evaluation: `LicenceFull`/`LicenceWarning` → state = entitlements built from the token (`licensed: true`, plan, expiresAt; display fields from the last server entitlements kept in memory or defaults), gate open. `LicenceReadOnly` → keep state licensed for display (no preview UI), `LicenseMutationGate.setLicensed(false)` + `setOfflineReadOnly(reason)`. **Never** call `enterPreviewMode()` on this path.
- `isDemoExperienceProvider` stays `entitlements == null || !licensed`, so offline read-only does not show preview UI.
- `EntitlementLifecycle`: a 1-minute periodic timer while signed in calls `touchLatestSeen()` then `reevaluate()`; when `reevaluate` produces `planEnded` it also calls `refresh()` once. Listen to `networkConnectivityProvider` false→true and call `refresh()` (Review Focus 2). Resume keeps calling `refresh()`.

- [ ] **Step 1: Write failing tests** with a `ProviderContainer`, fake auth repository (`me` succeeds / throws connectivity `DioException`), fake `LicenceStore`, and test verifier keys:
  - online with valid token → store saved, `offlineLicenceStateProvider` is `LicenceFull`, gate licensed.
  - offline, token verified 15 d ago → `LicenceWarning(daysLeft: 3)`, gate licensed.
  - offline, verified 18 d ago → `ReadOnly(offlineTooLong)`, gate closed, `gate.offlineReadOnlyReason == offlineTooLong`, preview seeding NOT called (fake `PreviewSessionService` records calls).
  - offline, no token stored → `ReadOnly(notVerified)`.
  - online but `me` has no `licence_token` → server entitlements applied, store untouched.
  - app open across plan end (Review Focus 1): evaluate before → full; advance fake clock past `expiresAt`, call `reevaluate()` → `ReadOnly(planEnded)` and a `refresh()` was requested.
  - read-only then connectivity returns and `me` succeeds → `LicenceFull`, gate open (Review Focus 2).
- [ ] **Step 2: Run** `flutter test test/features/licensing/account_entitlements_offline_test.dart` → FAIL.
- [ ] **Step 3: Implement** the notifier, gate and lifecycle changes. Make the notifier's clock and verifier injectable through providers so tests can override them.
- [ ] **Step 4: Run** the test, then `flutter test test/features/licensing` → PASS.
- [ ] **Step 5: Commit** `feat(client): enforce offline licence policy`.

### Task 6: App — stay signed in offline and no cold-start gap

**Files:**
- Modify: `apps/client/lib/features/auth/services/auth_service.dart` (`loadStoredSession`, `refreshStoredSession`)
- Modify: `apps/client/lib/features/auth/application/auth_provider.dart` (`tryAutoLogin` ~L601-680)
- Test: `apps/client/test/features/auth/offline_session_restore_test.dart`

**Interfaces:**
- Produces: `AuthSession? offlineSessionFromStoredTokens({required String accessToken, required String refreshToken})` on `AuthService` — the session currently built inline in `loadStoredSession`'s connectivity branch (user id from `JwtUtils.sessionUserId`, phone from JWT or `StorageKeys.accountPhone`, role from JWT, businesses from the business-list cache seeded by `seedBusinessListCache`).
- `refreshStoredSession`: on `NetworkExceptionClassifier.isConnectivityError(e)` return `offlineSessionFromStoredTokens(...)` instead of `null`; tokens stay stored. 401/403 unchanged (clear + null).
- `tryAutoLogin`: on `TimeoutException`, try `offlineSessionFromStoredTokens` from stored tokens before falling back to unauthenticated. Before setting the session/status, `await accountEntitlementsProvider.notifier.restoreFromDevice(accountId: JwtUtils.accountId(session.accessToken)!)` so the gate is correct on the first frame (Review Focus 5); then continue with `_applyEntitlementsAfterLogin` as today (background refresh).
- Logout and account switch call `LicenceStore.clear()`.

- [ ] **Step 1: Write failing tests** with a fake `AuthRepository` and in-memory storage:
  - expired access token + `refresh` throws connectivity error → `loadStoredSession` returns a session with the stored tokens; secure tokens still present.
  - expired access token + `refresh` returns 401 → `null` and tokens cleared.
  - expired access token + `refresh` returns 500 → `null`, tokens kept (unchanged behaviour).
  - (provider test) `tryAutoLogin` offline with a stored valid licence verified 1 day ago → status `authenticated`, gate licensed before `_applyEntitlementsAfterLogin` completes, preview seeding not called.
- [ ] **Step 2: Run** `flutter test test/features/auth/offline_session_restore_test.dart` → FAIL.
- [ ] **Step 3: Implement** the changes above.
- [ ] **Step 4: Run** the test, then `flutter test test/features/auth` → PASS.
- [ ] **Step 5: Commit** `fix(client): keep the session offline and apply the stored licence before first frame`.

### Task 7: App — banners, blocked-action dialog, offline notice on network-only screens

**Files:**
- Create: `apps/client/lib/features/licensing/presentation/offline_licence_banner.dart`
- Create: `apps/client/lib/shared/widgets/offline_required_notice.dart`
- Modify: `apps/client/lib/features/licensing/presentation/license_required_ui.dart`
- Modify: the shell widgets that host the top bar (desktop `app_top_bar.dart` area and the mobile shell) to show `OfflineLicenceBanner`
- Modify: Drive page, Plans & Pricing (desktop + mobile), Refer & Earn, WhatsApp link settings, collaboration invite screens — wrap their network content with `OfflineRequiredNotice` (confirm the exact list by searching for screens that call the API directly without a local fallback)
- Test: `apps/client/test/features/licensing/offline_licence_banner_test.dart`, `apps/client/test/shared/widgets/offline_required_notice_test.dart`

**Interfaces:**
- Consumes: `offlineLicenceStateProvider`, `LicenseMutationGate.offlineReadOnlyReason`, `networkConnectivityProvider`.
- Produces: `OfflineLicenceBanner()` (renders nothing for `LicenceFull`); `OfflineRequiredNotice({required Widget child, required String feature})`; `Future<void> showOfflineReadOnlyDialog(BuildContext, ReadOnlyReason, {required Future<void> Function() onRetry})`.
- `presentSubscriptionRequiredForError`: when `isLicenseRequiredError(error)` and `LicenseMutationGate.instance.offlineReadOnlyReason != null`, show `showOfflineReadOnlyDialog` (Retry calls `accountEntitlementsProvider.notifier.refresh()`) instead of the subscribe dialog.
- Exact copy:
  - Warning: `You've been offline for {N} days. Connect to the internet within {M} days to keep billing.` (`{M} day` singular when 1)
  - `offlineTooLong` / `notVerified`: `Read-only: connect to the internet to confirm your plan. Your data is safe and you can still view everything.`
  - `planEnded`: `Your plan has ended. Connect to the internet to renew.`
  - `clockMovedBack`: `Your device date looks wrong. Connect to the internet to continue billing.`
  - Offline notice: `You're offline. {feature} needs an internet connection.` with a `Retry` button.

- [ ] **Step 1: Write failing widget tests:**
  - banner: `LicenceWarning(daysOffline: 15, daysLeft: 3)` → shows `You've been offline for 15 days. Connect to the internet within 3 days to keep billing.`; `daysLeft: 1` → `within 1 day`.
  - banner: each `ReadOnlyReason` → its exact copy; `LicenceFull` → no text.
  - notice: `networkConnectivityProvider` false → `You're offline. Drive needs an internet connection.` and child not built; true → child shown.
  - dialog: gate reason `offlineTooLong` + `LicenseRequiredException` → read-only dialog shown, subscribe dialog not shown.
- [ ] **Step 2: Run** the two test files → FAIL.
- [ ] **Step 3: Implement** the widgets, the dialog routing and place the banner and notices.
- [ ] **Step 4: Run** `flutter analyze && flutter test` → PASS.
- [ ] **Step 5: Commit** `feat(client): offline licence banners and offline notices`.

### Task 8: Docs and release notes

**Files:**
- Modify: `docs/phase-2-scope.md` §2 table row 6 and §3.6 Status (built; what was and was not verified)
- Create: `docs/offline-licence-test-guide.md` — the manual matrix from spec §6, plus how to simulate: airplane mode, and moving the device date forward to stand in for days offline (moving it back tests the clock check)
- Modify: deployment notes (where API env vars are documented, e.g. `docs/deployment/`) with `LICENCE_SIGNING_PRIVATE_KEY`, `LICENCE_SIGNING_KEY_ID`, `OFFLINE_POLICY_ENFORCED` and the rule "set the key on production before releasing the app".

- [ ] **Step 1: Write** the three doc changes.
- [ ] **Step 2: Commit** `docs: offline licence policy status, test guide and deployment variables`.
