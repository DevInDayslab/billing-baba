import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const num = (value: unknown) => Number(value ?? 0);

export type DashboardRange = 7 | 30 | 90;

export type DashboardSummary = {
  rangeDays: number;
  totals: {
    accounts: number;
    businesses: number;
    licensedAccounts: number;
    /** Distinct accounts that signed in or refreshed a session in the last 30 days. */
    activeAccounts30d: number;
  };
  signups: { current: number; previous: number };
  /** Share of all accounts that ever paid, and of this range's signups that have. */
  conversion: {
    everPaidAccounts: number;
    overallRate: number;
    rangeSignups: number;
    rangeSignupsPaid: number;
    rangeRate: number;
  };
  planDistribution: { label: string; count: number }[];
  expiring: { in7Days: number; in30Days: number };
  signupSeries: { date: string; count: number }[];
  /** Null unless the admin holds `revenue.view`. */
  revenue: null | {
    total: number;
    current: number;
    previous: number;
    couponDiscountGiven: number;
    series: { date: string; amount: number }[];
  };
};

/** Aggregates only: nothing here touches customers' business transactions. */
export async function getDashboardSummary(
  db: Database,
  rangeDays: DashboardRange,
  includeRevenue: boolean,
): Promise<DashboardSummary> {
  const [totals] = rows<Row>(
    await db.execute(sql`
      select
        (select count(*) from accounts) as accounts,
        (select count(*) from businesses where is_deleted = false) as businesses,
        (select count(*) from accounts
           where current_plan <> 'no_plan' and plan_status = 'active'
             and plan_expires_at > now()) as licensed,
        (select count(distinct account_id) from refresh_tokens
           where created_at > now() - interval '30 days') as active30
    `),
  );

  const [signups] = rows<Row>(
    await db.execute(sql`
      select
        count(*) filter (where created_at > now() - make_interval(days => ${rangeDays})) as current,
        count(*) filter (where created_at <= now() - make_interval(days => ${rangeDays})
                           and created_at > now() - make_interval(days => ${rangeDays * 2})) as previous
      from accounts
    `),
  );

  const [conv] = rows<Row>(
    await db.execute(sql`
      with paid as (
        select distinct account_id from subscription_payments
        where payment_status = 'paid' and account_id is not null
      )
      select
        (select count(*) from paid) as ever_paid,
        (select count(*) from accounts
           where created_at > now() - make_interval(days => ${rangeDays})) as range_signups,
        (select count(*) from accounts a join paid p on p.account_id = a.id
           where a.created_at > now() - make_interval(days => ${rangeDays})) as range_paid
    `),
  );

  const distribution = rows<Row>(
    await db.execute(sql`
      with paid as (
        select distinct account_id from subscription_payments
        where payment_status = 'paid' and account_id is not null
      )
      select
        case
          when a.current_plan <> 'no_plan' and a.plan_status = 'active'
               and a.plan_expires_at > now() then a.current_plan::text
          when p.account_id is not null then 'lapsed'
          else 'free'
        end as label,
        count(*) as count
      from accounts a left join paid p on p.account_id = a.id
      group by 1 order by 2 desc
    `),
  );

  const [expiring] = rows<Row>(
    await db.execute(sql`
      select
        count(*) filter (where plan_expires_at <= now() + interval '7 days') as d7,
        count(*) as d30
      from accounts
      where current_plan <> 'no_plan' and plan_status = 'active'
        and plan_expires_at > now() and plan_expires_at <= now() + interval '30 days'
    `),
  );

  const signupSeries = rows<Row>(
    await db.execute(sql`
      select to_char(d, 'YYYY-MM-DD') as date, count(a.id) as count
      from generate_series(
        (current_date - ${rangeDays - 1}::int), current_date, interval '1 day') d
      left join accounts a on a.created_at::date = d::date
      group by d order by d
    `),
  );

  let revenue: DashboardSummary['revenue'] = null;
  if (includeRevenue) {
    const [rev] = rows<Row>(
      await db.execute(sql`
        select
          coalesce(sum(amount), 0) as total,
          coalesce(sum(amount) filter (where paid_at > now() - make_interval(days => ${rangeDays})), 0) as current,
          coalesce(sum(amount) filter (where paid_at <= now() - make_interval(days => ${rangeDays})
                                         and paid_at > now() - make_interval(days => ${rangeDays * 2})), 0) as previous
        from subscription_payments where payment_status = 'paid'
      `),
    );
    const [disc] = rows<Row>(
      await db.execute(sql`
        select coalesce(sum(discount_amount), 0) as discount
        from coupon_redemptions
        where redeemed_at > now() - make_interval(days => ${rangeDays})
      `),
    );
    const series = rows<Row>(
      await db.execute(sql`
        select to_char(d, 'YYYY-MM-DD') as date, coalesce(sum(p.amount), 0) as amount
        from generate_series(
          (current_date - ${rangeDays - 1}::int), current_date, interval '1 day') d
        left join subscription_payments p
          on p.payment_status = 'paid' and p.paid_at::date = d::date
        group by d order by d
      `),
    );
    revenue = {
      total: num(rev?.total),
      current: num(rev?.current),
      previous: num(rev?.previous),
      couponDiscountGiven: num(disc?.discount),
      series: series.map((r) => ({
        date: String(r.date),
        amount: num(r.amount),
      })),
    };
  }

  const accounts = num(totals?.accounts);
  const everPaid = num(conv?.ever_paid);
  const rangeSignups = num(conv?.range_signups);
  const rangePaid = num(conv?.range_paid);
  return {
    rangeDays,
    totals: {
      accounts,
      businesses: num(totals?.businesses),
      licensedAccounts: num(totals?.licensed),
      activeAccounts30d: num(totals?.active30),
    },
    signups: {
      current: num(signups?.current),
      previous: num(signups?.previous),
    },
    conversion: {
      everPaidAccounts: everPaid,
      overallRate: accounts ? everPaid / accounts : 0,
      rangeSignups,
      rangeSignupsPaid: rangePaid,
      rangeRate: rangeSignups ? rangePaid / rangeSignups : 0,
    },
    planDistribution: distribution.map((r) => ({
      label: String(r.label),
      count: num(r.count),
    })),
    expiring: { in7Days: num(expiring?.d7), in30Days: num(expiring?.d30) },
    signupSeries: signupSeries.map((r) => ({
      date: String(r.date),
      count: num(r.count),
    })),
    revenue,
  };
}
