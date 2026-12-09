import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import {
  loadReferralSettings,
  REFERRAL_HISTORY_EVENT,
  ReferralService,
  type ReferralSettings,
} from '../referrals/referral.service';
import { SubscriptionRepository } from '../subscription/subscription.repository';
import { AdminRepository } from './admin.repository';
import type { AdminActor } from './admin.types';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const iso = (value: unknown) =>
  value ? new Date(value as string | Date).toISOString() : null;
const like = (q: string) => `%${q.replace(/[%_\\]/g, '\\$&')}%`;

export type ReferralListQuery = {
  q?: string;
  status?: 'signed_up' | 'purchased';
  page: number;
  limit: number;
};

/** Referrals with both accounts' names, newest first. */
export async function listReferrals(db: Database, query: ReferralListQuery) {
  const search = query.q
    ? sql`and (rr.name ilike ${like(query.q)} or rr.phone ilike ${like(query.q)}
          or re.name ilike ${like(query.q)} or re.phone ilike ${like(query.q)}
          or r.code_used ilike ${like(query.q)})`
    : sql``;
  const status = query.status ? sql`and r.status = ${query.status}` : sql``;
  const from = sql`
    from referrals r
    join accounts rr on rr.id = r.referrer_account_id
    join accounts re on re.id = r.referee_account_id
    where true ${search} ${status}`;

  const [list, [count]] = await Promise.all([
    db.execute(sql`
      select r.id, r.code_used, r.status, r.reward_days, r.reward_state,
        r.signed_up_at, r.purchased_at, r.rewarded_at,
        rr.id as referrer_id, rr.name as referrer_name, rr.phone as referrer_phone,
        re.id as referee_id, re.name as referee_name, re.phone as referee_phone
      ${from}
      order by r.signed_up_at desc
      limit ${query.limit} offset ${(query.page - 1) * query.limit}`),
    db
      .execute(sql`select count(*)::int as n ${from}`)
      .then((r) => rows<Row>(r)),
  ]);

  return {
    total: Number(count?.n ?? 0),
    rows: rows<Row>(list).map((r) => ({
      id: String(r.id),
      code: String(r.code_used),
      status: String(r.status),
      rewardDays: Number(r.reward_days),
      rewardState: String(r.reward_state),
      signedUpAt: iso(r.signed_up_at),
      purchasedAt: iso(r.purchased_at),
      rewardedAt: iso(r.rewarded_at),
      referrer: {
        id: String(r.referrer_id),
        name: (r.referrer_name as string | null) ?? null,
        phone: (r.referrer_phone as string | null) ?? null,
      },
      referee: {
        id: String(r.referee_id),
        name: (r.referee_name as string | null) ?? null,
        phone: (r.referee_phone as string | null) ?? null,
      },
    })),
  };
}

/** Programme totals and current settings for the referrals page header. */
export async function getReferralOverview(db: Database) {
  const [[totals], settings] = await Promise.all([
    db
      .execute(sql`
        select count(*)::int as referrals,
          count(*) filter (where status = 'purchased')::int as purchased,
          coalesce(sum(reward_days) filter (where reward_state = 'applied'), 0)::int as days_applied,
          coalesce(sum(reward_days) filter (where reward_state = 'banked'), 0)::int as days_banked,
          count(distinct referrer_account_id)::int as referrers
        from referrals`)
      .then((r) => rows<Row>(r)),
    loadReferralSettings(db),
  ]);
  return {
    settings,
    totals: {
      referrals: Number(totals?.referrals ?? 0),
      purchased: Number(totals?.purchased ?? 0),
      referrers: Number(totals?.referrers ?? 0),
      daysApplied: Number(totals?.days_applied ?? 0),
      daysBanked: Number(totals?.days_banked ?? 0),
    },
  };
}

export async function updateReferralSettings(
  db: Database,
  actor: AdminActor,
  patch: Partial<ReferralSettings>,
): Promise<ReferralSettings> {
  return db.transaction(async (tx) => {
    const t = tx as unknown as Database;
    const before = await loadReferralSettings(t);
    const next = { ...before, ...patch };
    await t.execute(sql`
      insert into referral_settings (id, enabled, reward_days, max_total_reward_days, apply_window_days, updated_at)
      values ('default', ${next.enabled}, ${next.rewardDays}, ${next.maxTotalRewardDays}, ${next.applyWindowDays}, now())
      on conflict (id) do update set
        enabled = excluded.enabled,
        reward_days = excluded.reward_days,
        max_total_reward_days = excluded.max_total_reward_days,
        apply_window_days = excluded.apply_window_days,
        updated_at = now()`);
    await new AdminRepository(t).insertAudit(actor, {
      action: 'referral_settings.update',
      resourceType: 'referral_settings',
      summary: 'Changed referral programme settings',
      before: { ...before },
      after: { ...next },
    });
    return next;
  });
}

/**
 * Manually set the reward for one referral. Days > 0 grant that many days:
 * added to the referrer's licence now when they have an active self-managed
 * licence, otherwise banked for their next purchase. 0 cancels the reward.
 * Rewards already added to a licence cannot be changed here; use the
 * account's licence extend / revoke instead.
 */
export async function adjustReferralReward(
  db: Database,
  actor: AdminActor,
  input: { referralId: string; days: number; reason: string },
) {
  return db.transaction(async (tx) => {
    const t = tx as unknown as Database;
    const [ref] = rows<Row>(
      await t.execute(sql`
        select id, referrer_account_id, reward_days, reward_state from referrals
        where id = ${input.referralId}::uuid for update`),
    );
    if (!ref) throw new AppError('NOT_FOUND', 'Referral not found', 404);
    if (ref.reward_state === 'applied') {
      throw new AppError(
        'REWARD_ALREADY_APPLIED',
        "This reward is already on the referrer's licence. Use Extend or Revoke on their account instead.",
        409,
      );
    }
    const referrerId = String(ref.referrer_account_id);
    const before = {
      rewardDays: Number(ref.reward_days),
      rewardState: String(ref.reward_state),
    };

    let state: 'banked' | 'capped' | 'applied' = 'capped';
    let expiresAt: string | null = null;
    if (input.days === 0) {
      await t.execute(sql`
        update referrals set reward_days = 0, reward_state = 'capped', rewarded_at = now()
        where id = ${input.referralId}::uuid`);
    } else {
      await t.execute(sql`
        update referrals set reward_days = ${input.days}, reward_state = 'banked', rewarded_at = now()
        where id = ${input.referralId}::uuid`);
      state = 'banked';

      const [acc] = rows<Row>(
        await t.execute(sql`
          select current_plan, plan_status, plan_expires_at from accounts
          where id = ${referrerId}::uuid for update`),
      );
      const current = acc?.plan_expires_at
        ? new Date(acc.plan_expires_at as string)
        : null;
      const licensed =
        acc &&
        acc.current_plan !== 'no_plan' &&
        acc.plan_status === 'active' &&
        current !== null &&
        current > new Date();
      const repo = new SubscriptionRepository(t);
      const active = licensed
        ? await repo.getActiveSubscriptionForAccount(referrerId)
        : null;
      if (licensed && current && active && active.provider !== 'apple') {
        const days = await ReferralService.consumeBanked(t, referrerId);
        const next = new Date(current.getTime() + days * 86_400_000);
        await repo.setSubscriptionExpiry(active.id, next);
        const plan = {
          currentPlan: acc.current_plan as 'pro' | 'gold' | 'platinum',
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
          metadata: {
            days,
            referralId: input.referralId,
            adminId: actor.id,
            reason: input.reason,
          },
        });
        state = 'applied';
        expiresAt = next.toISOString();
      }
    }

    await new AdminRepository(t).insertAudit(actor, {
      action: 'referral.reward_adjust',
      resourceType: 'referral',
      resourceId: input.referralId,
      summary:
        input.days === 0
          ? 'Cancelled referral reward'
          : `Set referral reward to ${input.days} days (${state})`,
      before,
      after: { rewardDays: input.days, rewardState: state, reason: input.reason },
    });
    return { rewardDays: input.days, rewardState: state, expiresAt };
  });
}
