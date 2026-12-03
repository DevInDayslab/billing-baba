import { sql } from 'drizzle-orm';
import type { Database } from '../../db/client';

type Row = Record<string, unknown>;
const rows = <T extends Row>(result: unknown): T[] =>
  Array.from(result as ArrayLike<T>);
const num = (v: unknown) => Number(v ?? 0);

/**
 * Cost estimate for Billing Baba AI. We only store token totals per account
 * and day (not per model), so the estimate prices all tokens at the PRIMARY
 * model's list price. If calls fell back to the cheaper lite model the real
 * bill is lower. Defaults are public list prices in USD per million tokens
 * and should be checked against Google's current price list; override with
 * AI_COST_INPUT_USD_PER_MTOK, AI_COST_OUTPUT_USD_PER_MTOK and AI_USD_INR.
 */
const KNOWN_PRICES: Record<string, { input: number; output: number }> = {
  'gemini-flash-latest': { input: 0.3, output: 2.5 },
  'gemini-2.5-flash': { input: 0.3, output: 2.5 },
  'gemini-flash-lite-latest': { input: 0.1, output: 0.4 },
  'gemini-2.5-flash-lite': { input: 0.1, output: 0.4 },
};

export type AiPricing = {
  model: string;
  inputUsdPerMTok: number;
  outputUsdPerMTok: number;
  usdInr: number;
  /** 'env' when overridden, 'default' when taken from the built-in list, 'unknown-model' fallback. */
  source: 'env' | 'default' | 'unknown-model';
};

export function getAiPricing(env: NodeJS.ProcessEnv = process.env): AiPricing {
  const model = env.GEMINI_MODEL?.trim() || 'gemini-flash-latest';
  const usdInr = Number(env.AI_USD_INR) > 0 ? Number(env.AI_USD_INR) : 85;
  const envIn = Number(env.AI_COST_INPUT_USD_PER_MTOK);
  const envOut = Number(env.AI_COST_OUTPUT_USD_PER_MTOK);
  if (envIn > 0 && envOut > 0) {
    return {
      model,
      inputUsdPerMTok: envIn,
      outputUsdPerMTok: envOut,
      usdInr,
      source: 'env',
    };
  }
  const known = KNOWN_PRICES[model];
  const price = known ?? { input: 0.3, output: 2.5 };
  return {
    model,
    inputUsdPerMTok: price.input,
    outputUsdPerMTok: price.output,
    usdInr,
    source: known ? 'default' : 'unknown-model',
  };
}

export function estimateCostInr(
  pricing: AiPricing,
  inputTokens: number,
  outputTokens: number,
): number {
  const usd =
    (inputTokens / 1_000_000) * pricing.inputUsdPerMTok +
    (outputTokens / 1_000_000) * pricing.outputUsdPerMTok;
  return Math.round(usd * pricing.usdInr * 100) / 100;
}

type Totals = {
  turns: number;
  llmCalls: number;
  inputTokens: number;
  outputTokens: number;
  costInr: number;
};

function totals(pricing: AiPricing, r: Row | undefined): Totals {
  const inputTokens = num(r?.input_tokens);
  const outputTokens = num(r?.output_tokens);
  return {
    turns: num(r?.turns),
    llmCalls: num(r?.llm_calls),
    inputTokens,
    outputTokens,
    costInr: estimateCostInr(pricing, inputTokens, outputTokens),
  };
}

/** Monthly-equivalent price of the plan the account is on, from its latest subscription. */
const PLAN_MONTHLY_SQL = sql`(
  select round(sp.price * 30.0 / nullif(sp.duration_days, 0), 2)
  from subscriptions s join subscription_plans sp on sp.id = s.plan_catalog_id
  where s.account_id = a.id and s.status = 'active' and s.expires_at > now()
  order by s.created_at desc limit 1)`;

/**
 * `range` is a number of days, or null for all time. Long ranges are bucketed
 * (weekly up to a year, monthly beyond) so the chart stays readable.
 */
export async function getAiOverview(
  db: Database,
  range: number | null,
  includeRevenueCompare: boolean,
) {
  const pricing = getAiPricing();
  let rangeDays = range ?? 1;
  if (range === null) {
    const [first] = rows<Row>(
      await db.execute(sql`select min(day) as first_day from ai_usage`),
    );
    if (first?.first_day) {
      rangeDays = Math.max(
        1,
        Math.ceil(
          (Date.now() - new Date(first.first_day as string).getTime()) /
            86_400_000,
        ) + 1,
      );
    }
  }
  const bucket: 'day' | 'week' | 'month' =
    range === null
      ? rangeDays > 120
        ? 'month'
        : 'day'
      : rangeDays <= 90
        ? 'day'
        : rangeDays <= 365
          ? 'week'
          : 'month';
  const bucketStep = sql.raw(
    bucket === 'day'
      ? "interval '1 day'"
      : bucket === 'week'
        ? "interval '1 week'"
        : "interval '1 month'",
  );
  const bucketTrunc = sql.raw(`'${bucket}'`);
  const labelFmt = bucket === 'month' ? 'Mon YYYY' : 'YYYY-MM-DD';
  const since = sql`(current_date - make_interval(days => ${rangeDays - 1}))`;
  const [all] = rows<Row>(
    await db.execute(sql`
      select coalesce(sum(turns),0) as turns, coalesce(sum(llm_calls),0) as llm_calls,
             coalesce(sum(input_tokens),0) as input_tokens, coalesce(sum(output_tokens),0) as output_tokens,
             count(distinct account_id) as users
      from ai_usage where day >= ${since}`),
  );
  const [lifetime] = rows<Row>(
    await db.execute(sql`
      select coalesce(sum(turns),0) as turns, coalesce(sum(input_tokens),0) as input_tokens,
             coalesce(sum(output_tokens),0) as output_tokens, coalesce(sum(llm_calls),0) as llm_calls,
             count(distinct account_id) as users from ai_usage`),
  );
  const series = rows<Row>(
    await db.execute(sql`
      select to_char(d, ${labelFmt}) as date,
             coalesce(sum(u.turns),0) as turns, coalesce(sum(u.input_tokens),0) as input_tokens,
             coalesce(sum(u.output_tokens),0) as output_tokens
      from generate_series(date_trunc(${bucketTrunc}, ${since}::date), current_date, ${bucketStep}) d
      left join ai_usage u on u.day >= greatest(d::date, ${since}::date)
        and u.day < (d + ${bucketStep})::date
      group by d order by d`),
  );
  const byPlan = rows<Row>(
    await db.execute(sql`
      select case when a.current_plan <> 'no_plan' and a.plan_status = 'active' and a.plan_expires_at > now()
                  then 'Licensed now' else 'Licence since lapsed' end as bucket,
             count(distinct u.account_id) as users, sum(u.turns) as turns,
             sum(u.input_tokens) as input_tokens, sum(u.output_tokens) as output_tokens
      from ai_usage u join accounts a on a.id = u.account_id
      where u.day >= ${since} group by 1 order by 1`),
  );
  const top = rows<Row>(
    await db.execute(sql`
      select a.id, a.name, a.phone, a.current_plan,
             (a.current_plan <> 'no_plan' and a.plan_status = 'active' and a.plan_expires_at > now()) as licensed,
             sum(u.turns) as turns, sum(u.llm_calls) as llm_calls,
             sum(u.input_tokens) as input_tokens, sum(u.output_tokens) as output_tokens,
             ${PLAN_MONTHLY_SQL} as plan_monthly
      from ai_usage u join accounts a on a.id = u.account_id
      where u.day >= ${since}
      group by a.id order by sum(u.input_tokens + u.output_tokens) desc limit 10`),
  );

  const t = totals(pricing, all);
  const users = num(all?.users);
  const life = totals(pricing, lifetime);
  const months = rangeDays / 30;
  return {
    rangeDays: range === null ? null : rangeDays,
    allTime: range === null,
    bucket,
    pricing,
    totals: t,
    activeUsers: users,
    costPerActiveUserInr: users
      ? Math.round((t.costInr / users) * 100) / 100
      : 0,
    costPerTurnInr: t.turns
      ? Math.round((t.costInr / t.turns) * 1000) / 1000
      : 0,
    lifetime: { ...life, users: num(lifetime?.users) },
    series: series.map((r) => ({
      date: String(r.date),
      turns: num(r.turns),
      costInr: estimateCostInr(
        pricing,
        num(r.input_tokens),
        num(r.output_tokens),
      ),
    })),
    byPlan: byPlan.map((r) => {
      const x = totals(pricing, r);
      return {
        bucket: String(r.bucket),
        users: num(r.users),
        turns: x.turns,
        tokens: x.inputTokens + x.outputTokens,
        costInr: x.costInr,
      };
    }),
    topUsers: top.map((r) => {
      const x = totals(pricing, r);
      const monthly = r.plan_monthly === null ? null : num(r.plan_monthly);
      return {
        id: String(r.id),
        name: (r.name as string | null) ?? null,
        phone: String(r.phone),
        licensed: Boolean(r.licensed),
        turns: x.turns,
        tokens: x.inputTokens + x.outputTokens,
        costInr: x.costInr,
        planMonthlyInr: includeRevenueCompare ? monthly : null,
        // Cost over the period as a share of what the plan earns over the same period.
        costShareOfPlan:
          includeRevenueCompare && monthly && monthly > 0
            ? Math.round((x.costInr / (monthly * months)) * 1000) / 10
            : null,
      };
    }),
  };
}

export async function getAccountAi(
  db: Database,
  accountId: string,
  includeRevenueCompare: boolean,
) {
  const pricing = getAiPricing();
  const windowTotals = async (days: number | null) => {
    const [r] = rows<Row>(
      await db.execute(
        days === null
          ? sql`select coalesce(sum(turns),0) as turns, coalesce(sum(llm_calls),0) as llm_calls, coalesce(sum(input_tokens),0) as input_tokens, coalesce(sum(output_tokens),0) as output_tokens from ai_usage where account_id = ${accountId}::uuid`
          : sql`select coalesce(sum(turns),0) as turns, coalesce(sum(llm_calls),0) as llm_calls, coalesce(sum(input_tokens),0) as input_tokens, coalesce(sum(output_tokens),0) as output_tokens from ai_usage where account_id = ${accountId}::uuid and day >= current_date - make_interval(days => ${days - 1})`,
      ),
    );
    return totals(pricing, r);
  };
  const [d30, d90, life] = await Promise.all([
    windowTotals(30),
    windowTotals(90),
    windowTotals(null),
  ]);
  const series = rows<Row>(
    await db.execute(sql`
      select to_char(d, 'YYYY-MM-DD') as date, coalesce(u.turns,0) as turns,
             coalesce(u.input_tokens,0) as input_tokens, coalesce(u.output_tokens,0) as output_tokens
      from generate_series(current_date - 29, current_date, interval '1 day') d
      left join ai_usage u on u.account_id = ${accountId}::uuid and u.day = d::date
      order by d`),
  );
  const [plan] = rows<Row>(
    await db.execute(sql`
      select a.current_plan, ${PLAN_MONTHLY_SQL} as plan_monthly,
             (select max(day) from ai_usage where account_id = a.id) as last_used
      from accounts a where a.id = ${accountId}::uuid`),
  );
  const monthly =
    plan?.plan_monthly === null || plan?.plan_monthly === undefined
      ? null
      : num(plan.plan_monthly);
  return {
    pricing,
    last30Days: d30,
    last90Days: d90,
    lifetime: life,
    lastUsedOn: plan?.last_used
      ? new Date(plan.last_used as string).toISOString().slice(0, 10)
      : null,
    planMonthlyInr: includeRevenueCompare ? monthly : null,
    costShareOfPlan30d:
      includeRevenueCompare && monthly && monthly > 0
        ? Math.round((d30.costInr / monthly) * 1000) / 10
        : null,
    series: series.map((r) => ({
      date: String(r.date),
      turns: num(r.turns),
      costInr: estimateCostInr(
        pricing,
        num(r.input_tokens),
        num(r.output_tokens),
      ),
    })),
  };
}

/** Per-page 30-day AI usage for the accounts list. */
export async function loadAiUsageForAccounts(
  db: Database,
  accountIds: string[],
) {
  const map = new Map<string, { turns: number; costInr: number }>();
  if (accountIds.length === 0) return map;
  const pricing = getAiPricing();
  const ids = sql.join(
    accountIds.map((id) => sql`${id}::uuid`),
    sql`, `,
  );
  const list = rows<Row>(
    await db.execute(sql`
      select account_id, sum(turns) as turns, sum(input_tokens) as input_tokens, sum(output_tokens) as output_tokens
      from ai_usage where account_id in (${ids}) and day >= current_date - 29 group by account_id`),
  );
  for (const r of list) {
    map.set(String(r.account_id), {
      turns: num(r.turns),
      costInr: estimateCostInr(
        pricing,
        num(r.input_tokens),
        num(r.output_tokens),
      ),
    });
  }
  return map;
}
