import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import type { DbExecutor } from '../subscription/subscription.repository';
import { SubscriptionRepository } from '../subscription/subscription.repository';
import { loadAiUsageForAccounts } from './admin.ai.service';
import { loadUsageStats } from './admin.outreach.service';
import { AdminRepository } from './admin.repository';
import type { AdminActor } from './admin.types';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const iso = (value: unknown) =>
  value ? new Date(value as string | Date).toISOString() : null;

export const ADMIN_HISTORY_EVENTS = {
  ACTIVATED: 'ADMIN_ACTIVATED',
  EXTENDED: 'ADMIN_EXTENDED',
  REVOKED: 'ADMIN_REVOKED',
} as const;

const LICENSED_SQL = sql`(a.current_plan <> 'no_plan' and a.plan_status = 'active' and a.plan_expires_at > now())`;

export type AccountListQuery = {
  q?: string;
  status?: 'licensed' | 'lapsed' | 'free';
  page: number;
  limit: number;
};

export async function listAccounts(
  db: Database,
  query: AccountListQuery,
  includeAi = false,
) {
  const like = query.q ? `%${query.q.replace(/[%_]/g, '\\$&')}%` : null;
  const search = like
    ? sql`and (a.phone ilike ${like} or a.name ilike ${like} or a.email ilike ${like} or a.id::text = ${query.q})`
    : sql``;
  const status =
    query.status === 'licensed'
      ? sql`and ${LICENSED_SQL}`
      : query.status === 'lapsed'
        ? sql`and not ${LICENSED_SQL} and a.plan_expires_at is not null`
        : query.status === 'free'
          ? sql`and not ${LICENSED_SQL} and a.plan_expires_at is null`
          : sql``;
  const offset = (query.page - 1) * query.limit;

  const list = rows<Row>(
    await db.execute(sql`
      select a.id, a.name, a.phone, a.email, a.created_at, a.current_plan,
             a.plan_expires_at, ${LICENSED_SQL} as licensed,
             (select count(distinct u.business_id) from users u
                where u.account_id = a.id and u.role = 'owner' and u.is_deleted = false) as businesses
      from accounts a
      where true ${search} ${status}
      order by a.created_at desc
      limit ${query.limit} offset ${offset}
    `),
  );
  const [count] = rows<Row>(
    await db.execute(sql`
      select count(*) as total from accounts a where true ${search} ${status}
    `),
  );
  const ai = includeAi
    ? await loadAiUsageForAccounts(
        db,
        list.map((r) => String(r.id)),
      )
    : null;
  return {
    total: Number(count?.total ?? 0),
    rows: list.map((r) => ({
      ai: ai ? (ai.get(String(r.id)) ?? { turns: 0, costInr: 0 }) : null,
      id: String(r.id),
      name: (r.name as string | null) ?? null,
      phone: String(r.phone),
      email: (r.email as string | null) ?? null,
      createdAt: iso(r.created_at),
      plan: String(r.current_plan),
      planExpiresAt: iso(r.plan_expires_at),
      licensed: Boolean(r.licensed),
      businesses: Number(r.businesses ?? 0),
    })),
  };
}

/**
 * Account + licence information only. Business names are shown so support can
 * identify a customer; no invoices, parties or stock are ever selected.
 */
export async function getAccountDetail(db: Database, accountId: string) {
  const [account] = rows<Row>(
    await db.execute(sql`
      select a.id, a.name, a.phone, a.email, a.created_at, a.current_plan,
             a.plan_status, a.plan_expires_at, a.language, a.timezone,
             ${LICENSED_SQL} as licensed
      from accounts a where a.id = ${accountId}::uuid
    `),
  );
  if (!account) throw new AppError('NOT_FOUND', 'Account not found', 404);

  const usage = (await loadUsageStats(db, [accountId])).get(accountId) ?? null;

  const [activity] = rows<Row>(
    await db.execute(sql`
      select
        (select max(created_at) from refresh_tokens where account_id = ${accountId}::uuid) as last_active,
        (select count(*) from refresh_tokens where account_id = ${accountId}::uuid
           and revoked_at is null and expires_at > now()) as live_sessions`),
  );
  const devices = rows<Row>(
    await db.execute(sql`
      select distinct on (d.device_id, d.device_name) d.device_name, d.platform, d.app_version, d.last_sync_at
      from devices d
      join users u on u.business_id = d.business_id and u.account_id = ${accountId}::uuid and u.role = 'owner'
      where d.is_deleted = false
      order by d.device_id, d.device_name, d.last_sync_at desc nulls last
      limit 12`),
  );
  const [paySummary] = rows<Row>(
    await db.execute(sql`
      select count(*) filter (where payment_status = 'paid') as paid_count,
             coalesce(sum(amount) filter (where payment_status = 'paid'), 0) as paid_total,
             coalesce(sum(discount_amount) filter (where payment_status = 'paid'), 0) as discount_total,
             min(paid_at) filter (where payment_status = 'paid') as first_paid,
             max(paid_at) filter (where payment_status = 'paid') as last_paid
      from subscription_payments where account_id = ${accountId}::uuid`),
  );

  const businesses = rows<Row>(
    await db.execute(sql`
      select distinct b.id, b.name, b.created_at, b.is_deleted, b.business_type, b.business_category,
        b.state_code, (b.gstin is not null and trim(b.gstin) <> '') as has_gstin,
        (select count(*) from users m where m.business_id = b.id and m.is_deleted = false and m.is_active) as team_size,
        (select count(*) from sales_documents d where d.business_id = b.id and d.is_deleted = false
           and d.status = 'finalized' and d.document_type in ('tax_invoice','bill_of_supply','normal_invoice','pos')) as invoices
      from users u join businesses b on b.id = u.business_id
      where u.account_id = ${accountId}::uuid and u.role = 'owner'
      order by b.created_at
    `),
  );
  const subscriptions = rows<Row>(
    await db.execute(sql`
      select id, plan, status, provider, starts_at, expires_at, created_at
      from subscriptions where account_id = ${accountId}::uuid
      order by created_at desc limit 25
    `),
  );
  const payments = rows<Row>(
    await db.execute(sql`
      select id, amount, original_amount, discount_amount, coupon_code,
             payment_status, provider, paid_at, created_at
      from subscription_payments where account_id = ${accountId}::uuid
      order by created_at desc limit 25
    `),
  );
  const history = rows<Row>(
    await db.execute(sql`
      select id, event, old_plan, new_plan, metadata, created_at
      from subscription_history where account_id = ${accountId}::uuid
      order by created_at desc limit 50
    `),
  );

  return {
    id: String(account.id),
    name: (account.name as string | null) ?? null,
    phone: String(account.phone),
    email: (account.email as string | null) ?? null,
    createdAt: iso(account.created_at),
    plan: String(account.current_plan),
    planStatus: String(account.plan_status),
    planExpiresAt: iso(account.plan_expires_at),
    licensed: Boolean(account.licensed),
    language: String(account.language),
    timezone: String(account.timezone),
    usage,
    activity: {
      lastActiveAt: iso(activity?.last_active),
      liveSessions: Number(activity?.live_sessions ?? 0),
      devices: devices.map((d) => ({
        name: String(d.device_name),
        platform: String(d.platform),
        appVersion: String(d.app_version),
        lastSyncAt: iso(d.last_sync_at),
      })),
    },
    revenue: {
      paidPayments: Number(paySummary?.paid_count ?? 0),
      totalPaid: Number(paySummary?.paid_total ?? 0),
      couponSavings: Number(paySummary?.discount_total ?? 0),
      firstPaidAt: iso(paySummary?.first_paid),
      lastPaidAt: iso(paySummary?.last_paid),
    },
    businesses: businesses.map((b) => ({
      id: String(b.id),
      name: String(b.name),
      createdAt: iso(b.created_at),
      deleted: Boolean(b.is_deleted),
      type: (b.business_type as string | null) ?? null,
      category: (b.business_category as string | null) ?? null,
      stateCode: String(b.state_code),
      gstRegistered: Boolean(b.has_gstin),
      teamSize: Number(b.team_size ?? 0),
      invoices: Number(b.invoices ?? 0),
    })),
    subscriptions: subscriptions.map((s) => ({
      id: String(s.id),
      plan: String(s.plan),
      status: String(s.status),
      provider: String(s.provider),
      startsAt: iso(s.starts_at),
      expiresAt: iso(s.expires_at),
      createdAt: iso(s.created_at),
    })),
    payments: payments.map((p) => ({
      id: String(p.id),
      amount: String(p.amount),
      originalAmount: (p.original_amount as string | null) ?? null,
      discountAmount: (p.discount_amount as string | null) ?? null,
      couponCode: (p.coupon_code as string | null) ?? null,
      status: String(p.payment_status),
      provider: String(p.provider),
      paidAt: iso(p.paid_at),
      createdAt: iso(p.created_at),
    })),
    history: history.map((h) => ({
      id: String(h.id),
      event: String(h.event),
      oldPlan: String(h.old_plan),
      newPlan: String(h.new_plan),
      metadata: (h.metadata as Record<string, unknown> | null) ?? null,
      createdAt: iso(h.created_at),
    })),
  };
}

// ---- Licence actions -----------------------------------------------------

const DAY_MS = 24 * 60 * 60 * 1000;

function assertNotApple(
  active: { provider: string; expiresAt: Date | null } | null,
  verb: string,
) {
  if (
    active?.provider === 'apple' &&
    active.expiresAt &&
    active.expiresAt > new Date()
  ) {
    throw new AppError(
      'PROVIDER_CONFLICT',
      `This licence is billed through Apple, so it cannot be ${verb} here. Use App Store tooling instead.`,
      409,
    );
  }
}

async function loadAccount(repo: SubscriptionRepository, accountId: string) {
  const account = await repo.getAccountById(accountId);
  if (!account) throw new AppError('NOT_FOUND', 'Account not found', 404);
  return account;
}

function isLicensedNow(account: {
  currentPlan: string;
  planStatus: string;
  planExpiresAt: Date | null;
}) {
  return (
    account.currentPlan !== 'no_plan' &&
    account.planStatus === 'active' &&
    account.planExpiresAt !== null &&
    account.planExpiresAt > new Date()
  );
}

/** Licence mutations reuse the subscription repository so plan state stays single-sourced. */
export class AdminLicenceService {
  constructor(private readonly db: Database) {}

  async activate(
    actor: AdminActor,
    input: { accountId: string; durationDays: number; reason: string },
  ) {
    return this.db.transaction(async (tx) => {
      const repo = new SubscriptionRepository(tx as unknown as DbExecutor);
      const audit = new AdminRepository(tx as unknown as Database);
      const account = await loadAccount(repo, input.accountId);
      if (isLicensedNow(account)) {
        throw new AppError(
          'ALREADY_LICENSED',
          'This account already has an active licence. Extend it instead.',
          409,
        );
      }
      const [catalog] = await repo.getPurchasablePlans();
      if (!catalog)
        throw new AppError('INVALID_PLAN', 'No plan available', 500);

      const startsAt = new Date();
      const expiresAt = new Date(
        startsAt.getTime() + input.durationDays * DAY_MS,
      );
      await repo.expireActiveSubscriptionsForAccount(account.id);
      const subscription = await repo.createSubscription({
        accountId: account.id,
        plan: catalog.plan,
        planCatalogId: catalog.id,
        status: 'pending',
      });
      if (!subscription)
        throw new AppError('CREATE_FAILED', 'Could not activate', 500);
      await tx.execute(
        sql`update subscriptions set provider = 'admin' where id = ${subscription.id}::uuid`,
      );
      await repo.activateSubscription({
        subscriptionId: subscription.id,
        startsAt,
        expiresAt,
      });
      const plan = {
        currentPlan: catalog.plan,
        planStatus: 'active' as const,
        planExpiresAt: expiresAt,
      };
      await repo.updateAccountPlan({ accountId: account.id, ...plan });
      await repo.syncOwnedBusinessPlansFromAccount({
        accountId: account.id,
        ...plan,
      });
      await repo.insertHistory({
        accountId: account.id,
        oldPlan: account.currentPlan,
        newPlan: catalog.plan,
        event: ADMIN_HISTORY_EVENTS.ACTIVATED,
        metadata: {
          adminId: actor.id,
          reason: input.reason,
          days: input.durationDays,
        },
      });
      await audit.insertAudit(actor, {
        action: 'licence.activate',
        resourceType: 'account',
        resourceId: account.id,
        summary: `Activated licence for ${input.durationDays} days`,
        before: {
          plan: account.currentPlan,
          expiresAt: iso(account.planExpiresAt),
        },
        after: {
          plan: catalog.plan,
          expiresAt: expiresAt.toISOString(),
          reason: input.reason,
        },
      });
      return { plan: catalog.plan, expiresAt: expiresAt.toISOString() };
    });
  }

  async extend(
    actor: AdminActor,
    input: { accountId: string; days: number; reason: string },
  ) {
    return this.db.transaction(async (tx) => {
      const repo = new SubscriptionRepository(tx as unknown as DbExecutor);
      const audit = new AdminRepository(tx as unknown as Database);
      const account = await loadAccount(repo, input.accountId);
      if (!isLicensedNow(account) || !account.planExpiresAt) {
        throw new AppError(
          'NOT_LICENSED',
          'This account has no active licence. Activate one instead.',
          409,
        );
      }
      const active = await repo.getActiveSubscriptionForAccount(account.id);
      assertNotApple(active, 'extended');

      const expiresAt = new Date(
        account.planExpiresAt.getTime() + input.days * DAY_MS,
      );
      if (active) {
        await tx.execute(
          sql`update subscriptions set expires_at = ${expiresAt.toISOString()}::timestamptz, updated_at = now() where id = ${active.id}::uuid`,
        );
      }
      const plan = {
        currentPlan: account.currentPlan,
        planStatus: 'active' as const,
        planExpiresAt: expiresAt,
      };
      await repo.updateAccountPlan({ accountId: account.id, ...plan });
      await repo.syncOwnedBusinessPlansFromAccount({
        accountId: account.id,
        ...plan,
      });
      await repo.insertHistory({
        accountId: account.id,
        oldPlan: account.currentPlan,
        newPlan: account.currentPlan,
        event: ADMIN_HISTORY_EVENTS.EXTENDED,
        metadata: { adminId: actor.id, reason: input.reason, days: input.days },
      });
      await audit.insertAudit(actor, {
        action: 'licence.extend',
        resourceType: 'account',
        resourceId: account.id,
        summary: `Extended licence by ${input.days} days`,
        before: { expiresAt: account.planExpiresAt.toISOString() },
        after: { expiresAt: expiresAt.toISOString(), reason: input.reason },
      });
      return { plan: account.currentPlan, expiresAt: expiresAt.toISOString() };
    });
  }

  async revoke(
    actor: AdminActor,
    input: { accountId: string; reason: string },
  ) {
    return this.db.transaction(async (tx) => {
      const repo = new SubscriptionRepository(tx as unknown as DbExecutor);
      const audit = new AdminRepository(tx as unknown as Database);
      const account = await loadAccount(repo, input.accountId);
      if (!isLicensedNow(account)) {
        throw new AppError(
          'NOT_LICENSED',
          'This account has no active licence.',
          409,
        );
      }
      const active = await repo.getActiveSubscriptionForAccount(account.id);
      assertNotApple(active, 'revoked');

      await repo.cancelActiveSubscriptionsForAccount(account.id);
      const plan = {
        currentPlan: 'no_plan' as const,
        planStatus: 'active' as const,
        planExpiresAt: null,
      };
      await repo.updateAccountPlan({ accountId: account.id, ...plan });
      await repo.syncOwnedBusinessPlansFromAccount({
        accountId: account.id,
        ...plan,
      });
      await repo.insertHistory({
        accountId: account.id,
        oldPlan: account.currentPlan,
        newPlan: 'no_plan',
        event: ADMIN_HISTORY_EVENTS.REVOKED,
        metadata: { adminId: actor.id, reason: input.reason },
      });
      await audit.insertAudit(actor, {
        action: 'licence.revoke',
        resourceType: 'account',
        resourceId: account.id,
        summary: 'Revoked licence',
        before: {
          plan: account.currentPlan,
          expiresAt: iso(account.planExpiresAt),
        },
        after: { plan: 'no_plan', reason: input.reason },
      });
      return { plan: 'no_plan' as const, expiresAt: null };
    });
  }
}
