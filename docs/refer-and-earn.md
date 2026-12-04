# Refer & Earn: how the mechanism works

Implements `docs/phase-2-scope.md` section 3.4. This file describes the **server mechanism**. Codes can be entered in the app and during WhatsApp sign-up; admin screens are a separate follow-up.

## Rules
- Every account has one stable referral code (`BB` + 6 characters, no look-alike letters), created on first request.
- A new user enters a code once. The **referred user gets no benefit**; the referrer is rewarded only when the referred user completes their **first paid purchase** (Razorpay or Apple).
- Reward: `reward_days` (default **30**) extra licence days for the referrer. Rewards are not coupons.
- Fraud controls: no self-referral; one referral per account (database-unique); a code cannot be added after the first paid purchase or after `apply_window_days` (default 14) from sign-up; two accounts cannot refer each other; the reward is tied to one payment id, so replays and webhook races cannot reward twice; optional cap on total reward days per referrer.
- If the referrer has an active self-managed licence, the days are added to it immediately (new row in licence history, event `REFERRAL_REWARD`). If they have **no active licence, or are billed through Apple** (whose dates Apple owns), the days are **banked** and added when they next buy through Razorpay. These two behaviours answer the "still to confirm" items in the scope doc as defaults; the cap is **off** until decided.

## API (`/api/v1/referrals`, customer login required, allowed for unlicensed users)
| Method | Path | Purpose |
|--------|------|---------|
| GET | `/me` | Own code, share text, stats (referred, purchased, days earned, days waiting) and history (referee shown as first name and last 4 digits) |
| GET | `/preview?code=` | Whether a code exists (no personal data) |
| POST | `/apply {code}` | Referee enters a code. Errors: `REFERRAL_OWN_CODE`, `_CODE_NOT_FOUND`, `_ALREADY_REFERRED`, `_ALREADY_PURCHASED`, `_WINDOW_EXPIRED`, `_CIRCULAR`, `_DISABLED` |

Settings live in the single-row table `referral_settings` (`enabled`, `reward_days`, `max_total_reward_days`, `apply_window_days`); an admin screen for them is not built yet.

## Data
Migration `0105_referrals`: `referral_codes`, `referrals`, `referral_settings`.

## Not built yet
Admin screens (referral list, settings, manual adjustment), share link page on the website.

## WhatsApp sign-up
After the plan is chosen, the chat asks for an optional code. A code that is not a coupon is applied with the same `ReferralService.apply` (same rules and errors as the app). The payment link's paid purchase then rewards the referrer like any other first purchase. See `apps/api/src/modules/whatsapp/onboarding/service.ts` (`handleCode`).

## Tests
```bash
bun test tests/unit/referrals
TEST_DATABASE_URL=postgres://… bun test tests/integration/referrals.integration.test.ts   # scratch database only
```
