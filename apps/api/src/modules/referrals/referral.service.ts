import { sql } from 'drizzle-orm';
import { loadAppConfig } from '../../config/app_config';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { SubscriptionRepository } from '../subscription/subscription.repository';
import {
  type ApplyRejectReason,
  computeReward,
  decideApply,
  generateReferralCode,
  normalizeReferralCode,
  REFERRAL_CAP_WINDOW_DAYS,
  REFERRAL_MAX_REWARD_DAYS,
} from './referral.rules';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const iso = (v: unknown) => (v ? new Date(v as string).toISOString() : null);

export const REFERRAL_HISTORY_EVENT = 'REFERRAL_REWARD';

export type ReferralSettings = {
  enabled: boolean;
  rewardDays: number;
  maxTotalRewardDays: number | null;
  applyWindowDays: number;
};

const DEFAULT_SETTINGS: ReferralSettings = {
  enabled: true,
  rewardDays: 30,
  maxTotalRewardDays: REFERRAL_MAX_REWARD_DAYS,
  applyWindowDays: 14,
};

export async function loadReferralSettings(
  db: Database,
): Promise<ReferralSettings> {
  const [r] = rows<Row>(
    await db.execute(
      sql`select enabled, reward_days, max_total_reward_days, apply_window_days from referral_settings where id = 'default'`,
    ),
  );
  if (!r) return DEFAULT_SETTINGS;
  return {
    enabled: Boolean(r.enabled),
    rewardDays: Number(r.reward_days),
    maxTotalRewardDays:
      r.max_total_reward_days === null ? null : Number(r.max_total_reward_days),
    applyWindowDays: Number(r.apply_window_days),
  };
}

export class ReferralService {
  constructor(private readonly db: Database) {}

  /** The account's own code, created on first use (collisions are retried). */
  async ensureCode(accountId: string): Promise<string> {
    const [existing] = rows<Row>(
      await this.db.execute(
        sql`select code from referral_codes where account_id = ${accountId}::uuid`,
      ),
    );
    if (existing) return String(existing.code);

    for (let attempt = 0; attempt < 8; attempt++) {
      const code = generateReferralCode();
      const inserted = rows<Row>(
        await this.db.execute(sql`
          insert into referral_codes (account_id, code) values (${accountId}::uuid, ${code})
          on conflict do nothing returning code`),
      );
      if (inserted[0]) return String(inserted[0].code);
      // Either a code collision or a concurrent request for the same account.
      const [again] = rows<Row>(
        await this.db.execute(
          sql`select code from referral_codes where account_id = ${accountId}::uuid`,
        ),
      );
      if (again) return String(again.code);
    }
    throw new AppError(
      'CODE_GENERATION_FAILED',
      'Could not create a code',
      500,
    );
  }

  /** What the "Refer & Earn" screen shows. */
  async overview(accountId: string) {
    const [code, settings] = await Promise.all([
      this.ensureCode(accountId),
      loadReferralSettings(this.db),
    ]);
    const list = rows<Row>(
      await this.db.execute(sql`
        select r.id, r.status, r.reward_days, r.reward_state, r.signed_up_at, r.purchased_at, r.applied_at,
               a.name, a.phone
        from referrals r join accounts a on a.id = r.referee_account_id
        where r.referrer_account_id = ${accountId}::uuid
        order by r.signed_up_at desc limit 100`),
    );
    const [totals] = rows<Row>(
      await this.db.execute(sql`
        select count(*) as total,
               count(*) filter (where status = 'purchased') as purchased,
               coalesce(sum(reward_days) filter (where reward_state = 'applied'), 0) as applied_days,
               coalesce(sum(reward_days) filter (where reward_state = 'banked'), 0) as banked_days
        from referrals where referrer_account_id = ${accountId}::uuid`),
    );
    const [facts] = rows<Row>(
      await this.db.execute(sql`
        select
          exists(select 1 from referrals where referee_account_id = ${accountId}::uuid) as already_referred,
          exists(select 1 from subscription_payments where account_id = ${accountId}::uuid and payment_status = 'paid') as has_paid,
          (select extract(epoch from (now() - created_at)) / 86400.0 from accounts where id = ${accountId}::uuid) as age_days`),
    );
    // Same rules as apply(): the app only offers the "enter a code" box when it can work.
    const canEnterCode =
      settings.enabled &&
      !facts?.already_referred &&
      !facts?.has_paid &&
      Number(facts?.age_days ?? 0) <= settings.applyWindowDays;
    return {
      code,
      rewardDays: settings.rewardDays,
      enabled: settings.enabled,
      canEnterCode,
      joinedWithCode: Boolean(facts?.already_referred),
      shareLink: referralLink(code),
      shareText: `Billing Baba makes GST billing simple. Use my referral code ${code} when you buy your plan: ${referralLink(code)}`,
      stats: {
        referred: Number(totals?.total ?? 0),
        purchased: Number(totals?.purchased ?? 0),
        daysEarned: Number(totals?.applied_days ?? 0),
        daysWaiting: Number(totals?.banked_days ?? 0),
      },
      history: list.map((r) => ({
        id: String(r.id),
        // Referees see no benefit and the referrer sees only enough to recognise them.
        who: maskPerson(r.name as string | null, String(r.phone)),
        status: String(r.status),
        rewardDays: Number(r.reward_days),
        rewardState: String(r.reward_state),
        signedUpAt: iso(r.signed_up_at),
        purchasedAt: iso(r.purchased_at),
        appliedAt: iso(r.applied_at),
      })),
    };
  }

  /** Lets the sign-up screen confirm a code before the user continues. Reveals no personal data. */
  async preview(rawCode: string) {
    const code = normalizeReferralCode(rawCode);
    const [row] = rows<Row>(
      await this.db.execute(
        sql`select 1 as ok from referral_codes where code = ${code}`,
      ),
    );
    const settings = await loadReferralSettings(this.db);
    return { valid: Boolean(row) && settings.enabled, code };
  }

  /** The referee enters a code (app or WhatsApp). */
  async apply(refereeAccountId: string, rawCode: string) {
    const code = normalizeReferralCode(rawCode);
    const settings = await loadReferralSettings(this.db);

    return this.db.transaction(async (tx) => {
      const t = tx as unknown as Database;
      const [owner] = rows<Row>(
        await t.execute(
          sql`select account_id from referral_codes where code = ${code}`,
        ),
      );
      const referrerId = owner ? String(owner.account_id) : null;

      // Serialise per referee so two simultaneous requests cannot both pass the checks.
      await t.execute(
        sql`select pg_advisory_xact_lock(hashtext(${`referral:${refereeAccountId}`}))`,
      );
      const [facts] = rows<Row>(
        await t.execute(sql`
          select
            exists(select 1 from referrals where referee_account_id = ${refereeAccountId}::uuid) as already_referred,
            exists(select 1 from subscription_payments where account_id = ${refereeAccountId}::uuid and payment_status = 'paid') as has_paid,
            (select extract(epoch from (now() - created_at)) / 86400.0 from accounts where id = ${refereeAccountId}::uuid) as age_days,
            exists(select 1 from referrals where referrer_account_id = ${refereeAccountId}::uuid and referee_account_id = ${referrerId ?? refereeAccountId}::uuid) as circular`),
      );
      if (facts?.age_days === null || facts?.age_days === undefined) {
        throw new AppError('NOT_FOUND', 'Account not found', 404);
      }

      const decision = decideApply({
        enabled: settings.enabled,
        codeFound: Boolean(owner),
        referrerAccountId: referrerId,
        refereeAccountId,
        alreadyReferred: Boolean(facts.already_referred),
        refereeHasPaid: Boolean(facts.has_paid),
        refereeAgeDays: Number(facts.age_days),
        applyWindowDays: settings.applyWindowDays,
        referrerWasReferredByReferee: Boolean(facts.circular),
      });
      if (!decision.ok) {
        throw new AppError(
          `REFERRAL_${decision.reason}`,
          decision.message,
          400,
        );
      }

      await t.execute(sql`
        insert into referrals (referrer_account_id, referee_account_id, code_used)
        values (${referrerId}::uuid, ${refereeAccountId}::uuid, ${code})`);
      return { applied: true as const };
    });
  }

  /**
   * Called inside the payment transaction right after a payment is marked
   * paid (Razorpay and Apple). Rewards the referrer exactly once, on the
   * referee's first paid purchase. Safe to call for any payment: it does
   * nothing unless this is that first purchase of a referred account.
   */
  static async onPaidPurchase(
    db: Database,
    refereeAccountId: string,
    paymentId: string,
  ): Promise<{ rewarded: boolean; days: number }> {
    const none = { rewarded: false, days: 0 };
    const [paid] = rows<Row>(
      await db.execute(sql`
        select count(*) as n from subscription_payments
        where account_id = ${refereeAccountId}::uuid and payment_status = 'paid'`),
    );
    if (Number(paid?.n ?? 0) !== 1) return none;

    // The conditional update is the idempotency guard: a replay finds no 'signed_up' row.
    const [claimed] = rows<Row>(
      await db.execute(sql`
        update referrals
        set status = 'purchased', purchased_at = now(), reward_payment_id = ${paymentId}::uuid
        where referee_account_id = ${refereeAccountId}::uuid and status = 'signed_up'
        returning id, referrer_account_id`),
    );
    if (!claimed) return none;
    const referralId = String(claimed.id);
    const referrerId = String(claimed.referrer_account_id);

    const settings = await loadReferralSettings(db);
    // Lock the referrer's account row so concurrent rewards add up correctly.
    const [referrer] = rows<Row>(
      await db.execute(sql`
        select id, current_plan, plan_status, plan_expires_at from accounts
        where id = ${referrerId}::uuid for update`),
    );
    if (!referrer || !settings.enabled) {
      await db.execute(
        sql`update referrals set reward_state = 'capped', rewarded_at = now() where id = ${referralId}::uuid`,
      );
      return none;
    }

    const [earned] = rows<Row>(
      await db.execute(sql`
        select coalesce(sum(reward_days), 0) as days from referrals
        where referrer_account_id = ${referrerId}::uuid and reward_state in ('applied','banked')
          and rewarded_at > now() - make_interval(days => ${REFERRAL_CAP_WINDOW_DAYS}::int)`),
    );
    const reward = computeReward({
      rewardDays: settings.rewardDays,
      maxTotalRewardDays: settings.maxTotalRewardDays,
      earnedSoFar: Number(earned?.days ?? 0),
    });
    if (reward.days <= 0) {
      await db.execute(
        sql`update referrals set reward_state = 'capped', reward_days = 0, rewarded_at = now() where id = ${referralId}::uuid`,
      );
      return none;
    }

    const repo = new SubscriptionRepository(db);
    const expiresAt = referrer.plan_expires_at
      ? new Date(referrer.plan_expires_at as string)
      : null;
    const licensed =
      referrer.current_plan !== 'no_plan' &&
      referrer.plan_status === 'active' &&
      expiresAt !== null &&
      expiresAt > new Date();
    const active = licensed
      ? await repo.getActiveSubscriptionForAccount(referrerId)
      : null;
    // Apple dates are owned by Apple's notifications, so extending them here would be overwritten.
    const canExtendNow =
      licensed && active !== null && active.provider !== 'apple';

    if (canExtendNow && expiresAt && active) {
      const next = new Date(expiresAt.getTime() + reward.days * 86_400_000);
      await repo.setSubscriptionExpiry(active.id, next);
      const plan = {
        currentPlan: referrer.current_plan as 'pro' | 'gold' | 'platinum',
        planStatus: 'active' as const,
        planExpiresAt: next,
      };
      await repo.updateAccountPlan({ accountId: referrerId, ...plan });
      await repo.syncOwnedBusinessPlansFromAccount({
        accountId: referrerId,
        ...plan,
      });
      await repo.insertHistory({
        accountId: referrerId,
        oldPlan: plan.currentPlan,
        newPlan: plan.currentPlan,
        event: REFERRAL_HISTORY_EVENT,
        metadata: { days: reward.days, referralId },
      });
      await db.execute(sql`
        update referrals set reward_days = ${reward.days}, reward_state = 'applied',
          rewarded_at = now(), applied_at = now() where id = ${referralId}::uuid`);
    } else {
      // No active self-managed licence: keep the days and add them to the next purchase.
      await db.execute(sql`
        update referrals set reward_days = ${reward.days}, reward_state = 'banked', rewarded_at = now()
        where id = ${referralId}::uuid`);
    }
    return { rewarded: true, days: reward.days };
  }

  /** Banked days owed to an account that is about to start a new licence period. */
  static async consumeBanked(db: Database, accountId: string): Promise<number> {
    const list = rows<Row>(
      await db.execute(sql`
        update referrals set reward_state = 'applied', applied_at = now()
        where referrer_account_id = ${accountId}::uuid and reward_state = 'banked'
        returning reward_days`),
    );
    return list.reduce((n, r) => n + Number(r.reward_days), 0);
  }
}

/** Public page that shows the code and how to use it. */
export function referralLink(code: string): string {
  const base = loadAppConfig().websiteUrl.replace(/\/+$/, '');
  return `${base}/r/${encodeURIComponent(code)}`;
}

function maskPerson(name: string | null, phone: string): string {
  const last4 = phone.replace(/\D/g, '').slice(-4);
  const first = (name ?? '').trim().split(/\s+/)[0];
  return first ? `${first} (••${last4})` : `••${last4}`;
}

export type { ApplyRejectReason };
