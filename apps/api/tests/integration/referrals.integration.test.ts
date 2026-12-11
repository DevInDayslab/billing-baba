/**
 * Refer & Earn integration tests (real Postgres, stubbed Razorpay). Needs
 * migration 0105; run with TEST_DATABASE_URL against a scratch database.
 */
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { createHmac, randomUUID } from 'node:crypto';

const TEST_DB = process.env.TEST_DATABASE_URL;
if (TEST_DB) {
  process.env.DATABASE_URL = TEST_DB;
  process.env.APP_NAME ??= 'test';
  process.env.NODE_ENV ??= 'test';
  process.env.HOST ??= '127.0.0.1';
  process.env.PORT ??= '3997';
  process.env.API_PREFIX ??= '/api/v1';
  process.env.LOG_LEVEL ??= 'silent';
  process.env.JWT_SECRET ??= 'unit-test-customer-secret';
  process.env.RAZORPAY_KEY_ID ??= 'rzp_test_key';
  process.env.RAZORPAY_KEY_SECRET ??= 'rzp_test_secret';
  process.env.RAZORPAY_WEBHOOK_SECRET ??= 'rzp_webhook_secret';
}

import { eq, sql } from 'drizzle-orm';
import { loadAppConfig } from '../../src/config/app_config';
import { closeDatabase, getDb } from '../../src/db/client';
import { accounts, subscriptionPlans } from '../../src/db/schema';
import { ReferralService } from '../../src/modules/referrals/referral.service';
import { SubscriptionService } from '../../src/modules/subscription/subscription.service';
import { createTestApp, uniqueIndianMobile } from '../helpers/app';
import { ensureAccount } from '../helpers/auth-session';

const db = () => {
  const h = getDb();
  if (!h) throw new Error('no db');
  return h;
};

function makeService() {
  const service = new SubscriptionService(loadAppConfig());
  (service as unknown as { razorpay: unknown }).razorpay = {
    createOrder: async (i: { amountPaise: number }) => ({
      id: `order_${randomUUID().slice(0, 12)}`,
      amount: i.amountPaise,
      currency: 'INR',
    }),
    getKeyId: () => 'rzp_test_key',
    verifyPaymentSignature: () => true,
    verifyWebhookSignature: (raw: string | Buffer, sig: string) =>
      createHmac('sha256', 'rzp_webhook_secret').update(raw).digest('hex') ===
      sig,
  };
  return service;
}

async function newAccount() {
  const id = await ensureAccount(uniqueIndianMobile('7'), 'Referral Tester');
  await db().execute(
    sql`update accounts set email = ${`${id}@example.test`} where id = ${id}::uuid`,
  );
  return id;
}

let plan: typeof subscriptionPlans.$inferSelect;

/** Referee buys: order then verify. */
async function buy(service: SubscriptionService, accountId: string) {
  const order = await service.createOrder({ accountId, planId: plan.id });
  const payId = `pay_${randomUUID().slice(0, 10)}`;
  await service.verifyPayment({
    accountId,
    paymentUuid: order.paymentUuid,
    razorpayOrderId: order.razorpayOrderId,
    razorpayPaymentId: payId,
    razorpaySignature: 'sig',
  });
  return { order, payId };
}

async function expiryOf(accountId: string) {
  const [row] = await db()
    .select()
    .from(accounts)
    .where(eq(accounts.id, accountId));
  return row?.planExpiresAt ?? null;
}
const DAY = 86_400_000;

describe.skipIf(!TEST_DB)('Refer & Earn (integration)', () => {
  beforeAll(async () => {
    const [p] = await db()
      .select()
      .from(subscriptionPlans)
      .where(eq(subscriptionPlans.plan, 'pro'))
      .limit(1);
    if (!p) throw new Error('pro plan not seeded');
    plan = p;
    await db().execute(
      sql`update referral_settings set enabled = true, reward_days = 30, max_total_reward_days = null, apply_window_days = 14 where id = 'default'`,
    );
  });
  afterAll(async () => {
    await closeDatabase();
  });

  test('every account gets one stable code', async () => {
    const svc = new ReferralService(db());
    const a = await newAccount();
    const code = await svc.ensureCode(a);
    expect(code).toMatch(/^BB[A-Z2-9]{6}$/);
    expect(await svc.ensureCode(a)).toBe(code);
    const other = await svc.ensureCode(await newAccount());
    expect(other).not.toBe(code);
    expect((await svc.preview(` ${code.toLowerCase()} `)).valid).toBe(true);
    expect((await svc.preview('BBNOPE22')).valid).toBe(false);
  });

  test('capture rules: self, unknown, duplicate, circular, after purchase, window', async () => {
    const svc = new ReferralService(db());
    const subs = makeService();
    const referrer = await newAccount();
    const referee = await newAccount();
    const code = await svc.ensureCode(referrer);

    await expect(svc.apply(referrer, code)).rejects.toMatchObject({
      code: 'REFERRAL_OWN_CODE',
    });
    await expect(svc.apply(referee, 'BBZZZZZZ')).rejects.toMatchObject({
      code: 'REFERRAL_CODE_NOT_FOUND',
    });

    expect(await svc.apply(referee, code.toLowerCase())).toEqual({
      applied: true,
    });
    await expect(svc.apply(referee, code)).rejects.toMatchObject({
      code: 'REFERRAL_ALREADY_REFERRED',
    });
    // The referrer cannot now use the referee's code (they would refer each other).
    const refereeCode = await svc.ensureCode(referee);
    await expect(svc.apply(referrer, refereeCode)).rejects.toMatchObject({
      code: 'REFERRAL_CIRCULAR',
    });

    const buyer = await newAccount();
    await buy(subs, buyer);
    await expect(svc.apply(buyer, code)).rejects.toMatchObject({
      code: 'REFERRAL_ALREADY_PURCHASED',
    });

    const old = await newAccount();
    await db().execute(
      sql`update accounts set created_at = now() - interval '30 days' where id = ${old}::uuid`,
    );
    await expect(svc.apply(old, code)).rejects.toMatchObject({
      code: 'REFERRAL_WINDOW_EXPIRED',
    });
  });

  test('first paid purchase extends a licensed referrer by 30 days, once', async () => {
    const svc = new ReferralService(db());
    const subs = makeService();
    const referrer = await newAccount();
    await buy(subs, referrer); // referrer is licensed
    const before = await expiryOf(referrer);
    expect(before).not.toBeNull();

    const referee = await newAccount();
    await svc.apply(referee, await svc.ensureCode(referrer));
    const { order } = await buy(subs, referee);

    const after = await expiryOf(referrer);
    expect((after as Date).getTime() - (before as Date).getTime()).toBe(
      30 * DAY,
    );
    const view = await svc.overview(referrer);
    expect(view.stats).toMatchObject({
      referred: 1,
      purchased: 1,
      daysEarned: 30,
      daysWaiting: 0,
    });
    expect(view.history[0]?.status).toBe('purchased');
    expect(view.history[0]?.who).not.toContain('@');

    // Replays: verify again and a webhook delivery must not reward again.
    await subs.verifyPayment({
      accountId: referee,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: 'whatever',
      razorpaySignature: 'sig',
    });
    expect(((await expiryOf(referrer)) as Date).getTime()).toBe(
      (after as Date).getTime(),
    );

    // The referee's second purchase earns nothing more.
    await buy(subs, referee);
    expect(((await expiryOf(referrer)) as Date).getTime()).toBe(
      (after as Date).getTime(),
    );

    // History shows the reward for the referrer.
    const [h] = (await db().execute(
      sql`select count(*)::int n from subscription_history where account_id = ${referrer}::uuid and event = 'REFERRAL_REWARD'`,
    )) as unknown as { n: number }[];
    expect(h?.n).toBe(1);
  });

  test('unlicensed referrer: days are banked, then added on their next purchase', async () => {
    const svc = new ReferralService(db());
    const subs = makeService();
    const referrer = await newAccount(); // never bought
    const referee = await newAccount();
    await svc.apply(referee, await svc.ensureCode(referrer));
    await buy(subs, referee);

    expect(await expiryOf(referrer)).toBeNull();
    expect((await svc.overview(referrer)).stats).toMatchObject({
      daysEarned: 0,
      daysWaiting: 30,
    });

    const { order } = await buy(subs, referrer);
    const expiry = (await expiryOf(referrer)) as Date;
    const paidAt = Date.now();
    const expected = paidAt + (plan.durationDays + 30) * DAY;
    expect(Math.abs(expiry.getTime() - expected)).toBeLessThan(60_000);
    expect((await svc.overview(referrer)).stats).toMatchObject({
      daysEarned: 30,
      daysWaiting: 0,
    });
    expect(order.amount).toBeGreaterThan(0);

    // Used once: another purchase (an advance renewal) adds only the plan's
    // days after the current expiry, not the banked days again.
    const second = await buy(subs, referrer);
    const exp2 = (await expiryOf(referrer)) as Date;
    expect(exp2.getTime() - expiry.getTime()).toBe(plan.durationDays * DAY);
    expect(second.payId).toBeTruthy();
  });

  test('advance renewal stacks the new term after the current expiry', async () => {
    const subs = makeService();
    const buyer = await newAccount();
    await buy(subs, buyer);
    const first = (await expiryOf(buyer)) as Date;

    await buy(subs, buyer);
    const second = (await expiryOf(buyer)) as Date;
    expect(second.getTime() - first.getTime()).toBe(plan.durationDays * DAY);

    // The active subscription row (purchase/renewal dates) matches the account.
    const current = await subs.getCurrent(buyer);
    expect(current.expiresAt).toBe(second.toISOString());
    expect(current.renewalDate).toBe(second.toISOString());

    const [h] = (await db().execute(
      sql`select metadata from subscription_history where account_id = ${buyer}::uuid and event = 'RENEWED' order by created_at desc limit 1`,
    )) as unknown as { metadata: Record<string, unknown> }[];
    expect(h?.metadata.advanceRenewal).toBe(true);
    expect(h?.metadata.previousExpiresAt).toBe(first.toISOString());
  });

  test('per-referrer cap trims and then stops rewards', async () => {
    const svc = new ReferralService(db());
    const subs = makeService();
    await db().execute(
      sql`update referral_settings set max_total_reward_days = 40 where id = 'default'`,
    );
    try {
      const referrer = await newAccount();
      const code = await svc.ensureCode(referrer);
      const days: number[] = [];
      for (let i = 0; i < 3; i++) {
        const referee = await newAccount();
        await svc.apply(referee, code);
        await buy(subs, referee);
        const v = await svc.overview(referrer);
        days.push(v.stats.daysEarned + v.stats.daysWaiting);
      }
      expect(days).toEqual([30, 40, 40]);
      const v = await svc.overview(referrer);
      expect(v.history.map((h) => h.rewardDays).sort()).toEqual([0, 10, 30]);
    } finally {
      await db().execute(
        sql`update referral_settings set max_total_reward_days = null where id = 'default'`,
      );
    }
  });

  test('default cap: at most 60 days (two referrals) per rolling year', async () => {
    const svc = new ReferralService(db());
    const subs = makeService();
    const referrer = await newAccount();
    const code = await svc.ensureCode(referrer);
    const days: number[] = [];
    for (let i = 0; i < 3; i++) {
      const referee = await newAccount();
      await svc.apply(referee, code);
      await buy(subs, referee);
      const v = await svc.overview(referrer);
      days.push(v.stats.daysEarned + v.stats.daysWaiting);
    }
    expect(days).toEqual([30, 60, 60]);

    // Once the earlier rewards are over a year old, the referrer can earn again.
    await db().execute(
      sql`update referrals set rewarded_at = now() - interval '366 days' where referrer_account_id = ${referrer}::uuid and reward_days > 0`,
    );
    const referee = await newAccount();
    await svc.apply(referee, code);
    await buy(subs, referee);
    const v = await svc.overview(referrer);
    expect(v.history.map((h) => h.rewardDays).sort()).toEqual([0, 30, 30, 30]);
  });

  test('disabled programme rejects codes', async () => {
    const svc = new ReferralService(db());
    await db().execute(
      sql`update referral_settings set enabled = false where id = 'default'`,
    );
    try {
      const referrer = await newAccount();
      const code = await svc.ensureCode(referrer);
      await expect(svc.apply(await newAccount(), code)).rejects.toMatchObject({
        code: 'REFERRAL_DISABLED',
      });
    } finally {
      await db().execute(
        sql`update referral_settings set enabled = true where id = 'default'`,
      );
    }
  });

  test('HTTP: me, preview and apply work for an unlicensed new user', async () => {
    const app = await createTestApp();
    process.env.ENFORCE_ACCOUNT_LICENSE = 'true';
    try {
      const referrer = await newAccount();
      const referee = await newAccount();
      const tok = (id: string) =>
        app.jwt.sign({ account_id: id, phone: '+910000000000' });
      const call = (
        method: 'GET' | 'POST',
        url: string,
        token?: string,
        body?: object,
      ) =>
        app.inject({
          method,
          url: `/api/v1/referrals${url}`,
          headers: token ? { authorization: `Bearer ${token}` } : {},
          payload: body,
        });

      expect((await call('GET', '/me')).statusCode).toBe(401);
      const me = (await call('GET', '/me', tok(referrer))).json();
      expect(me.data.code).toMatch(/^BB/);
      expect(me.data.rewardDays).toBe(30);
      expect(me.data.canEnterCode).toBe(true);
      expect(
        (
          await call('GET', `/preview?code=${me.data.code}`, tok(referee))
        ).json().data.valid,
      ).toBe(true);
      const bad = await call('POST', '/apply', tok(referee), {
        code: 'BBNOPE22',
      });
      expect(bad.statusCode).toBe(400);
      expect(bad.json().error.code).toBe('REFERRAL_CODE_NOT_FOUND');
      const ok = await call('POST', '/apply', tok(referee), {
        code: me.data.code,
      });
      expect(ok.statusCode).toBe(200);
      const after = (await call('GET', '/me', tok(referee))).json();
      expect(after.data.canEnterCode).toBe(false);
      expect(after.data.joinedWithCode).toBe(true);
      expect((await call('POST', '/apply', tok(referee), {})).statusCode).toBe(
        400,
      );
    } finally {
      process.env.ENFORCE_ACCOUNT_LICENSE = 'false';
      await app.close();
    }
  });
});
