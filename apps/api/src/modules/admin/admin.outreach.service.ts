import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { CouponRepository } from '../coupons/coupon.repository';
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
  /** me | none | <admin id> */
  assigned?: string;
  page: number;
  limit: number;
};

const like = (q: string) => `%${q.replace(/[%_\\]/g, '\\$&')}%`;

function leadFilters(q: LeadQuery, meId: string) {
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
  const assigned =
    q.assigned === 'me'
      ? sql`and asg.admin_user_id = ${meId}::uuid`
      : q.assigned === 'none'
        ? sql`and asg.admin_user_id is null`
        : q.assigned && /^[0-9a-f-]{36}$/i.test(q.assigned)
          ? sql`and asg.admin_user_id = ${q.assigned}::uuid`
          : sql``;
  return sql`${bounds} ${search} ${contact} ${assigned}`;
}

const FROM = sql`
  from accounts a
  left join lateral (
    select c.created_at, c.outcome, c.channel, c.admin_name, c.note, c.coupon_code, c.follow_up_at
    from renewal_contacts c where c.account_id = a.id order by c.created_at desc limit 1
  ) lc on true
  left join lateral (
    select count(*)::int as n from renewal_contacts c where c.account_id = a.id
  ) cnt on true
  left join account_assignments asg on asg.account_id = a.id
  left join admin_users au on au.id = asg.admin_user_id`;

const SELECT = sql`
  select a.id, a.name, a.phone, a.email, a.current_plan, a.plan_expires_at,
    (select s.provider from subscriptions s where s.account_id = a.id order by s.created_at desc limit 1) as provider,
    ceil(extract(epoch from (a.plan_expires_at - now())) / 86400.0) as days_left,
    lc.created_at as last_contact_at, lc.outcome as last_outcome, lc.channel as last_channel,
    lc.admin_name as last_by, lc.note as last_note, lc.coupon_code as last_coupon,
    lc.follow_up_at, cnt.n as contact_count,
    asg.admin_user_id as assigned_id, au.name as assigned_name`;

function serializeLead(r: Row, withOutreach: boolean) {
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
    contactCount: Number(r.contact_count ?? 0),
    lastContactAt: iso(r.last_contact_at),
    lastOutcome: (r.last_outcome as string | null) ?? null,
    lastChannel: (r.last_channel as string | null) ?? null,
    lastContactBy: (r.last_by as string | null) ?? null,
    lastNote: (r.last_note as string | null) ?? null,
    lastCoupon: (r.last_coupon as string | null) ?? null,
    followUpAt: iso(r.follow_up_at),
    followUpDue: followUp !== null && followUp <= new Date(),
    assignedToId: (r.assigned_id as string | null) ?? null,
    assignedToName: (r.assigned_name as string | null) ?? null,
  };
}

/** Licences about to lapse (or just lapsed) with contact status. Listing only; reminders are not sent from here. */
export async function listRenewalLeads(
  db: Database,
  q: LeadQuery,
  principal: AdminPrincipal,
) {
  const where = leadFilters(q, principal.id);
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
  return {
    total: Number(count?.total ?? 0),
    rows: list.map((r) => serializeLead(r, withOutreach)),
  };
}

const EXPORT_CAP = 5000;

export async function exportRenewalLeadsCsv(
  db: Database,
  q: LeadQuery,
  principal: AdminPrincipal,
  actor: AdminActor,
): Promise<string> {
  const where = leadFilters(q, principal.id);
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
      assigned: q.assigned ?? null,
      rows: list.length,
    },
  });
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
      'Assigned to',
      'Times contacted',
      'Last contacted',
      'Last channel',
      'Last outcome',
      'Last contacted by',
      'Coupon offered',
      'Next follow-up',
      'Last note',
    ],
    list.map((r) => [
      r.name,
      r.phone,
      r.email,
      r.current_plan,
      r.provider,
      date(r.plan_expires_at),
      Number(r.days_left),
      r.assigned_name,
      Number(r.contact_count ?? 0),
      date(r.last_contact_at),
      r.last_channel,
      r.last_outcome,
      r.last_by,
      r.last_coupon,
      date(r.follow_up_at),
      r.last_note,
    ]),
  );
}

export async function listContacts(db: Database, accountId: string) {
  const list = rows<Row>(
    await db.execute(sql`
      select id, admin_user_id, admin_name, channel, outcome, note, coupon_code, follow_up_at, created_at
      from renewal_contacts where account_id = ${accountId}::uuid
      order by created_at desc limit 100`),
  );
  const [assignment] = rows<Row>(
    await db.execute(sql`
      select asg.admin_user_id, au.name from account_assignments asg
      join admin_users au on au.id = asg.admin_user_id
      where asg.account_id = ${accountId}::uuid`),
  );
  return {
    assignedToId: (assignment?.admin_user_id as string | undefined) ?? null,
    assignedToName: (assignment?.name as string | undefined) ?? null,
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

export async function assignAccounts(
  db: Database,
  actor: AdminActor,
  input: { accountIds: string[]; adminUserId: string | null },
) {
  return db.transaction(async (tx) => {
    const t = tx as unknown as Database;
    let assignee: { id: string; name: string } | null = null;
    if (input.adminUserId) {
      const [row] = rows<Row>(
        await t.execute(sql`
          select u.id, u.name from admin_users u join admin_roles r on r.id = u.role_id
          where u.id = ${input.adminUserId}::uuid and u.is_active
            and (r.key = 'super_admin' or 'outreach.log' = any(r.permissions))`),
      );
      if (!row) {
        throw new AppError(
          'VALIDATION_ERROR',
          'That person cannot work on renewals.',
          400,
        );
      }
      assignee = { id: String(row.id), name: String(row.name) };
    }
    for (const accountId of input.accountIds) {
      if (assignee) {
        await t.execute(sql`
          insert into account_assignments (account_id, admin_user_id, assigned_by)
          values (${accountId}::uuid, ${assignee.id}::uuid, ${actor.id}::uuid)
          on conflict (account_id) do update
            set admin_user_id = excluded.admin_user_id, assigned_by = excluded.assigned_by, assigned_at = now()`);
      } else {
        await t.execute(
          sql`delete from account_assignments where account_id = ${accountId}::uuid`,
        );
      }
    }
    await new AdminRepository(t).insertAudit(actor, {
      action: assignee ? 'outreach.assign' : 'outreach.unassign',
      resourceType: 'account',
      resourceId:
        input.accountIds.length === 1 ? input.accountIds[0] : undefined,
      summary: assignee
        ? `Assigned ${input.accountIds.length} account(s) to ${assignee.name}`
        : `Unassigned ${input.accountIds.length} account(s)`,
      after: { accountIds: input.accountIds, assignedTo: assignee?.id ?? null },
    });
    return {
      assignedToId: assignee?.id ?? null,
      assignedToName: assignee?.name ?? null,
    };
  });
}

/** Staff who can take renewal work (for the assignee picker and filter). */
export async function listAssignees(db: Database) {
  const list = rows<Row>(
    await db.execute(sql`
      select u.id, u.name, r.name as role_name from admin_users u
      join admin_roles r on r.id = u.role_id
      where u.is_active and (r.key = 'super_admin' or 'outreach.log' = any(r.permissions))
      order by u.name`),
  );
  return list.map((r) => ({
    id: String(r.id),
    name: String(r.name),
    role: String(r.role_name),
  }));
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
