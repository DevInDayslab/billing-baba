import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { CouponRepository } from '../coupons/coupon.repository';
import type { NotificationService } from '../notifications/notification.service';
import { PLAN_DISPLAY_NAMES } from '../subscription/subscription.constants';
import { toCsv } from './admin.csv';
import { AdminRepository } from './admin.repository';
import type { AdminActor, AdminPrincipal } from './admin.types';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const iso = (value: unknown) =>
  value ? new Date(value as string | Date).toISOString() : null;

export const CONTACT_CHANNELS = [
  'call',
  'whatsapp',
  'sms',
  'email',
  'visit',
] as const;
export const CONTACT_OUTCOMES = [
  'no_answer',
  'call_back',
  'interested',
  'renewed',
  'not_interested',
  'wrong_number',
  'other',
] as const;

export type LeadQuery = {
  window: 'upcoming' | 'expired';
  days: number;
  q?: string;
  /** never | contacted | followup_due */
  contact?: string;
  page: number;
  limit: number;
};

const like = (q: string) => `%${q.replace(/[%_\\]/g, '\\$&')}%`;

function leadFilters(q: LeadQuery) {
  const bounds =
    q.window === 'upcoming'
      ? sql`a.current_plan <> 'no_plan' and a.plan_status = 'active'
            and a.plan_expires_at > now()
            and a.plan_expires_at <= now() + make_interval(days => ${q.days})`
      : sql`a.plan_expires_at is not null and a.plan_expires_at <= now()
            and a.plan_expires_at > now() - make_interval(days => ${q.days})`;
  const search = q.q
    ? sql`and (a.phone ilike ${like(q.q)} or a.name ilike ${like(q.q)} or a.email ilike ${like(q.q)})`
    : sql``;
  const contact =
    q.contact === 'never'
      ? sql`and lc.created_at is null`
      : q.contact === 'contacted'
        ? sql`and lc.created_at is not null`
        : q.contact === 'followup_due'
          ? sql`and lc.follow_up_at is not null and lc.follow_up_at <= now()`
          : sql``;
  return sql`${bounds} ${search} ${contact}`;
}

const FROM = sql`
  from accounts a
  left join lateral (
    select c.created_at, c.outcome, c.channel, c.admin_name, c.note, c.coupon_code, c.follow_up_at
    from renewal_contacts c where c.account_id = a.id order by c.created_at desc limit 1
  ) lc on true
  left join lateral (
    select count(*)::int as n from renewal_contacts c where c.account_id = a.id
  ) cnt on true`;

const SELECT = sql`
  select a.id, a.name, a.phone, a.email, a.current_plan, a.plan_expires_at,
    (select s.provider from subscriptions s where s.account_id = a.id order by s.created_at desc limit 1) as provider,
    ceil(extract(epoch from (a.plan_expires_at - now())) / 86400.0) as days_left,
    lc.created_at as last_contact_at, lc.outcome as last_outcome, lc.channel as last_channel,
    lc.admin_name as last_by, lc.note as last_note, lc.coupon_code as last_coupon,
    lc.follow_up_at, cnt.n as contact_count`;

function serializeLead(r: Row, withOutreach: boolean, usage?: UsageStats) {
  const base = {
    id: String(r.id),
    name: (r.name as string | null) ?? null,
    phone: String(r.phone),
    email: (r.email as string | null) ?? null,
    plan: String(r.current_plan),
    planExpiresAt: iso(r.plan_expires_at),
    daysLeft: Number(r.days_left),
    provider: (r.provider as string | null) ?? null,
  };
  if (!withOutreach) return base;
  const followUp = r.follow_up_at ? new Date(r.follow_up_at as string) : null;
  return {
    ...base,
    usage: usage ?? null,
    contactCount: Number(r.contact_count ?? 0),
    lastContactAt: iso(r.last_contact_at),
    lastOutcome: (r.last_outcome as string | null) ?? null,
    lastChannel: (r.last_channel as string | null) ?? null,
    lastContactBy: (r.last_by as string | null) ?? null,
    lastNote: (r.last_note as string | null) ?? null,
    lastCoupon: (r.last_coupon as string | null) ?? null,
    followUpAt: iso(r.follow_up_at),
    followUpDue: followUp !== null && followUp <= new Date(),
  };
}

/** Licences about to lapse (or just lapsed) with contact status. Listing only; reminders are not sent from here. */
export async function listRenewalLeads(
  db: Database,
  q: LeadQuery,
  principal: AdminPrincipal,
) {
  const where = leadFilters(q);
  const order =
    q.window === 'upcoming'
      ? sql`a.plan_expires_at asc`
      : sql`a.plan_expires_at desc`;
  const list = rows<Row>(
    await db.execute(sql`${SELECT} ${FROM} where ${where}
      order by ${order} limit ${q.limit} offset ${(q.page - 1) * q.limit}`),
  );
  const [count] = rows<Row>(
    await db.execute(sql`select count(*) as total ${FROM} where ${where}`),
  );
  const withOutreach = principal.permissions.has('outreach.view');
  const usage = withOutreach
    ? await loadUsageStats(
        db,
        list.map((r) => String(r.id)),
      )
    : new Map<string, UsageStats>();
  return {
    total: Number(count?.total ?? 0),
    rows: list.map((r) =>
      serializeLead(r, withOutreach, usage.get(String(r.id))),
    ),
  };
}

const EXPORT_CAP = 5000;

/** Finalised sales invoices only (not estimates, orders, challans or returns). */
const BILLING_DOC_TYPES = sql`('tax_invoice','bill_of_supply','normal_invoice','pos')`;

export type UsageStats = {
  last30Days: number;
  last12Months: number;
  thisLicencePeriod: number;
  lifetime: number;
  lastInvoiceAt: string | null;
};

/**
 * How much a customer actually uses the product, as COUNTS of finalised sales
 * invoices across the businesses they own. No amounts, parties or items are
 * read, so this stays an aggregate (docs/phase-2-scope.md 3.5).
 */
export async function loadUsageStats(
  db: Database,
  accountIds: string[],
): Promise<Map<string, UsageStats>> {
  const map = new Map<string, UsageStats>();
  if (accountIds.length === 0) return map;
  const ids = sql.join(
    accountIds.map((id) => sql`${id}::uuid`),
    sql`, `,
  );
  const list = rows<Row>(
    await db.execute(sql`
      select a.id,
        count(d.id) filter (where d.document_date > now() - interval '30 days') as c30,
        count(d.id) filter (where d.document_date > now() - interval '365 days') as c365,
        count(d.id) filter (where ls.starts_at is not null and d.document_date >= ls.starts_at) as cperiod,
        count(d.id) as clife,
        max(d.document_date) as last_at
      from accounts a
      left join lateral (
        select s.starts_at from subscriptions s
        where s.account_id = a.id and s.starts_at is not null
        order by s.starts_at desc limit 1
      ) ls on true
      left join users u on u.account_id = a.id and u.role = 'owner' and u.is_deleted = false
      left join sales_documents d on d.business_id = u.business_id
        and d.is_deleted = false and d.status = 'finalized'
        and d.document_type in ${BILLING_DOC_TYPES}
      where a.id in (${ids})
      group by a.id`),
  );
  for (const r of list) {
    map.set(String(r.id), {
      last30Days: Number(r.c30),
      last12Months: Number(r.c365),
      thisLicencePeriod: Number(r.cperiod),
      lifetime: Number(r.clife),
      lastInvoiceAt: iso(r.last_at),
    });
  }
  return map;
}

export async function exportRenewalLeadsCsv(
  db: Database,
  q: LeadQuery,
  principal: AdminPrincipal,
  actor: AdminActor,
): Promise<string> {
  const where = leadFilters(q);
  const order =
    q.window === 'upcoming'
      ? sql`a.plan_expires_at asc`
      : sql`a.plan_expires_at desc`;
  const list = rows<Row>(
    await db.execute(
      sql`${SELECT} ${FROM} where ${where} order by ${order} limit ${EXPORT_CAP}`,
    ),
  );
  await new AdminRepository(db).insertAudit(actor, {
    action: 'outreach.export',
    resourceType: 'licence_expiry',
    summary: `Exported ${list.length} ${q.window} licence rows as CSV`,
    after: {
      window: q.window,
      days: q.days,
      q: q.q ?? null,
      contact: q.contact ?? null,
      rows: list.length,
    },
  });
  const usage = await loadUsageStats(
    db,
    list.map((r) => String(r.id)),
  );
  const date = (v: unknown) =>
    v ? new Date(v as string).toISOString().slice(0, 10) : '';
  return toCsv(
    [
      'Name',
      'Phone',
      'Email',
      'Plan',
      'Billing',
      'Expiry date',
      'Days left',
      'Invoices last 30 days',
      'Invoices last 12 months',
      'Invoices this licence period',
      'Invoices lifetime',
      'Last invoice date',
      'Times contacted',
      'Last contacted',
      'Last channel',
      'Last outcome',
      'Last contacted by',
      'Coupon offered',
      'Next follow-up',
      'Last note',
    ],
    list.map((r) => {
      const u = usage.get(String(r.id));
      return [
        r.name,
        r.phone,
        r.email,
        r.current_plan,
        r.provider,
        date(r.plan_expires_at),
        Number(r.days_left),
        u?.last30Days ?? 0,
        u?.last12Months ?? 0,
        u?.thisLicencePeriod ?? 0,
        u?.lifetime ?? 0,
        date(u?.lastInvoiceAt),
        Number(r.contact_count ?? 0),
        date(r.last_contact_at),
        r.last_channel,
        r.last_outcome,
        r.last_by,
        r.last_coupon,
        date(r.follow_up_at),
        r.last_note,
      ];
    }),
  );
}

export async function listContacts(db: Database, accountId: string) {
  const list = rows<Row>(
    await db.execute(sql`
      select id, admin_user_id, admin_name, channel, outcome, note, coupon_code, follow_up_at, created_at
      from renewal_contacts where account_id = ${accountId}::uuid
      order by created_at desc limit 100`),
  );
  return {
    contacts: list.map((r) => ({
      id: String(r.id),
      adminUserId: (r.admin_user_id as string | null) ?? null,
      adminName: (r.admin_name as string | null) ?? null,
      channel: String(r.channel),
      outcome: String(r.outcome),
      note: (r.note as string | null) ?? null,
      couponCode: (r.coupon_code as string | null) ?? null,
      followUpAt: iso(r.follow_up_at),
      createdAt: iso(r.created_at),
    })),
  };
}

export async function logContact(
  db: Database,
  principal: AdminPrincipal,
  actor: AdminActor,
  input: {
    accountId: string;
    channel: string;
    outcome: string;
    note?: string | null;
    couponCode?: string | null;
    followUpAt?: Date | null;
  },
) {
  return db.transaction(async (tx) => {
    const t = tx as unknown as Database;
    const [account] = rows<Row>(
      await t.execute(
        sql`select id from accounts where id = ${input.accountId}::uuid`,
      ),
    );
    if (!account) throw new AppError('NOT_FOUND', 'Account not found', 404);

    let couponCode: string | null = null;
    if (input.couponCode) {
      const coupon = await new CouponRepository(t).findByCode(
        input.couponCode.trim(),
      );
      if (!coupon) {
        throw new AppError('VALIDATION_ERROR', 'Unknown coupon code.', 400);
      }
      couponCode = coupon.code;
    }
    if (input.followUpAt && input.followUpAt.getTime() < Date.now() - 60_000) {
      throw new AppError(
        'VALIDATION_ERROR',
        'Follow-up must be in the future.',
        400,
      );
    }

    const [row] = rows<Row>(
      await t.execute(sql`
        insert into renewal_contacts (account_id, admin_user_id, admin_name, channel, outcome, note, coupon_code, follow_up_at)
        values (${input.accountId}::uuid, ${principal.id}::uuid, ${principal.name}, ${input.channel}, ${input.outcome},
                ${input.note?.trim() || null}, ${couponCode}, ${input.followUpAt?.toISOString() ?? null})
        returning id, created_at`),
    );
    await new AdminRepository(t).insertAudit(actor, {
      action: 'outreach.log',
      resourceType: 'account',
      resourceId: input.accountId,
      summary: `Logged ${input.channel} contact: ${input.outcome.replace('_', ' ')}`,
      after: {
        channel: input.channel,
        outcome: input.outcome,
        couponCode,
        followUpAt: input.followUpAt?.toISOString() ?? null,
      },
    });
    return { id: String(row?.id), createdAt: iso(row?.created_at) };
  });
}

/**
 * Sends the approved WhatsApp renewal reminder and records it as a contact,
 * so the expiry list shows who was reminded and when.
 */
export async function sendRenewalReminder(
  db: Database,
  notifications: NotificationService,
  principal: AdminPrincipal,
  actor: AdminActor,
  accountId: string,
) {
  const [account] = rows<Row>(
    await db.execute(
      sql`select id, name, phone, current_plan, plan_expires_at from accounts where id = ${accountId}::uuid`,
    ),
  );
  if (!account) throw new AppError('NOT_FOUND', 'Account not found', 404);
  if (!account.phone) {
    throw new AppError(
      'VALIDATION_ERROR',
      'This account has no phone number.',
      400,
    );
  }
  if (!account.plan_expires_at) {
    throw new AppError(
      'VALIDATION_ERROR',
      'This account has no plan expiry to remind about.',
      400,
    );
  }

  const { expiry } = await deliverRenewalReminder(notifications, {
    accountId,
    phone: String(account.phone),
    name: account.name as string | null,
    plan: String(account.current_plan),
    expiresAt: new Date(account.plan_expires_at as string),
  });

  await logContact(db, principal, actor, {
    accountId,
    channel: 'whatsapp',
    outcome: 'other',
    note: `Renewal reminder sent on WhatsApp (expires ${expiry}).`,
  });
  return { sent: true };
}

/** India calendar day, used to send at most one reminder per account per day. */
export const indiaDay = (d = new Date()) =>
  d.toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });

/** Sends the approved template; throws AppError when WhatsApp refuses it. */
export async function deliverRenewalReminder(
  notifications: NotificationService,
  input: {
    accountId: string;
    phone: string;
    name: string | null;
    plan: string;
    expiresAt: Date;
  },
): Promise<{ expiry: string }> {
  const expiry = input.expiresAt.toLocaleDateString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  });
  const result = await notifications.sendRenewalReminder(
    input.phone,
    {
      name: input.name?.trim() || 'there',
      plan: PLAN_DISPLAY_NAMES[input.plan] ?? input.plan,
      expiry,
    },
    // One reminder per account per (Indian) day; a double click or a second job run does not send twice.
    { idempotencyKey: `renewal:${input.accountId}:${indiaDay()}` },
  );
  if (!result.success) {
    const code = result.error?.code;
    throw new AppError(
      code === 'NOT_CONFIGURED' ? 'REMINDER_NOT_CONFIGURED' : 'REMINDER_FAILED',
      code === 'NOT_CONFIGURED'
        ? 'WhatsApp renewal reminders are not set up on this server.'
        : `WhatsApp did not accept the reminder (${result.error?.message ?? 'unknown error'}).`,
      code === 'NOT_CONFIGURED' ? 503 : 502,
    );
  }
  return { expiry };
}

/** Active, in-date coupons a rep can offer, without needing coupon permissions. */
export async function listOfferableCoupons(db: Database) {
  const list = rows<Row>(
    await db.execute(sql`
      select code, discount_value, max_discount_amount, valid_to from coupons
      where is_active and (valid_from is null or valid_from <= now()) and (valid_to is null or valid_to > now())
      order by created_at desc limit 50`),
  );
  return list.map((r) => ({
    code: String(r.code),
    discountPercent: Number(r.discount_value),
    maxDiscountAmount:
      r.max_discount_amount === null ? null : Number(r.max_discount_amount),
    validTo: iso(r.valid_to),
  }));
}
