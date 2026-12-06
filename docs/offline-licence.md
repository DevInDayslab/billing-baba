# Offline licence: setup and test guide

Phase 2 §3.6. Design: [superpowers/specs/2026-12-05-offline-licence-policy-design.md](./superpowers/specs/2026-12-05-offline-licence-policy-design.md).

## What it does

- The app stays signed in when it opens with no internet, even days later.
- The server signs the account's licence (`licence_token` on `GET /auth/me`). The app keeps it and can detect any change to it.
- Counted from the last successful online check:
  - days 1–14: everything works;
  - days 15, 16, 17: a "connect soon" banner;
  - from day 18: read-only. Everything stays visible, but creating and editing are blocked until the app checks in again.
- The moment the plan's end date passes, the app is read-only, online or offline, with no grace days.
- Setting the device date backwards makes the app read-only until the next online check.
- Drive, Plans & Pricing, Refer & Earn and WhatsApp number linking show "You're offline" instead of failing.
- No data is ever deleted or changed by any of this.

## Setup (do this before releasing the app)

1. Generate a key pair once, on a trusted machine:

   ```
   cd apps/api
   bun run scripts/generate-licence-key.ts
   ```

   It prints `LICENCE_SIGNING_KEY_ID`, `LICENCE_SIGNING_PRIVATE_KEY` and a Dart line containing the public key.

2. Set the API environment variables on production (and staging):

   | Variable | Value |
   |---|---|
   | `LICENCE_SIGNING_PRIVATE_KEY` | The printed private key, one line with `\n` escapes. Secret: never commit it. |
   | `LICENCE_SIGNING_KEY_ID` | The printed key id, e.g. `lk-20261205`. |
   | `OFFLINE_POLICY_ENFORCED` | Leave empty (defaults to `true`). Set `false` only as an emergency switch to turn the 14 + 3 day limit off for everyone. Plan end date, signature and clock checks stay on. |

3. Paste the printed Dart line into `apps/client/lib/features/licensing/domain/licence_public_keys.dart` (the public key is safe to commit).
   Check it before building a release (fails while the list is empty):

   ```
   cd apps/client
   flutter test test/features/licensing/licence_public_keys_release_test.dart --dart-define=LICENCE_RELEASE_CHECK=true
   ```

4. **Release order: API first, then the app.**
   - If the app ships without the public key, or the API has no signing key, no licence can be verified. Every updated device is then read-only whenever it is offline (online it still follows the server).
   - To check the API is ready, call `GET /api/v1/auth/me` with a valid token. The response must contain `licence_token`.

### Rotating the key

1. Generate a new pair.
2. Add the new public key to `licence_public_keys.dart` next to the old one, and release the app.
3. Once most users have that version, switch the API to the new private key and key id.
4. Remove the old public key in a later release.

## Test guide

To stand in for days offline, turn the network off (airplane mode, or disconnect the PC) and move the device date **forward**. Moving the date **back** tests the clock check.

Start every case by opening the app online once, so it receives a signed licence.

| # | Steps | Expected |
|---|---|---|
| 1 | Close the app, go offline, open the app | Signed in, no login screen, no "preview" flash; billing works |
| 2 | Offline, date +5 days, open | Full use, no banner |
| 3 | Offline, date +15 days, open | Orange banner: "You've been offline for 15 days. Connect to the internet within 3 days to keep billing."; billing still works |
| 4 | Offline, date +18 days, open | Red read-only banner; bills, parties and reports visible; saving a sale shows "Can't save right now" with Retry |
| 5 | From case 4, reconnect | Within a moment the banner disappears and saving works, without restarting; queued changes sync |
| 6 | Account whose plan ends in a few minutes, app open online | At the end time saving stops, then the existing renew/preview screen appears |
| 7 | Plan end date passed, offline | Read-only: "Your plan has ended. Connect to the internet to renew." |
| 8 | Online once, then offline with the date set 2 days back | Read-only: "Your device date looks wrong. Connect to the internet to continue billing." |
| 9 | Sign out while online, sign in again | Works as before |
| 10 | Offline, open Drive / Plans & Pricing / Refer & Earn / Settings › WhatsApp | "You're offline. … needs an internet connection." with Retry |
| 11 | Revoke the session on the server (or let the refresh token expire), then open online | Signed out (unchanged) |
| 12 | After updating the app, open it offline before it has ever been online | Read-only until it connects once |

Automated tests:
- API: `bun test tests/unit/entitlements/licence-token.test.ts`
- App: `flutter test test/features/licensing test/features/auth/offline_auto_login_test.dart test/features/auth/auth_service_offline_session_test.dart`
