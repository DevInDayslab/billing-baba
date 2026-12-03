/**
 * Coupon checkout integration tests (real Postgres, stubbed Razorpay). Needs
 * migrations through 0101 applied, so they only run with TEST_DATABASE_URL:
 *   TEST_DATABASE_URL=postgres://… JWT_SECRET=… RAZORPAY_KEY_ID=x RAZORPAY_KEY_SECRET=y \
 *     RAZORPAY_WEBHOOK_SECRET=z bun test tests/integration/coupons.integration.test.ts
 */
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { createHmac, randomUUID } from 'node:crypto';

const TEST_DB = process.env.TEST_DATABASE_URL;
if (TEST_DB) {
  process.env.DATABASE_URL = TEST_DB;
  process.env.APP_NAME ??= 'test';
  process.env.NODE_ENV ??= 'test';
  process.env.HOST ??= '127.0.0.1';
  process.env.PORT ??= '3999';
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
import {
  couponRedemptions,
  coupons,
  subscriptionPayments,
  subscriptionPlans,
} from '../../src/db/schema';
import { SubscriptionService } from '../../src/modules/subscription/subscription.service';
import { createTestApp, uniqueIndianMobile } from '../helpers/app';
import { ensureAccount } from '../helpers/auth-session';

const db = () => {
  const handle = getDb();
  if (!handle) throw new Error('no db');
  return handle;
};

let orderSeq = 0;
function makeService() {
  const service = new SubscriptionService(loadAppConfig());
  const created: { amountPaise: number }[] = [];
  // Razorpay is the only network edge; stub it and record what would be charged.
  (service as unknown as { razorpay: unknown }).razorpay = {
    createOrder: async (input: { amountPaise: number }) => {
      created.push({ amountPaise: input.amountPaise });
      orderSeq += 1;
      return {
        id: `order_${randomUUID().slice(0, 12)}_${orderSeq}`,
        amount: input.amountPaise,
        currency: 'INR',
      };
    },
    getKeyId: () => 'rzp_test_key',
    verifyPaymentSignature: () => true,
    verifyWebhookSignature: (raw: string | Buffer, signature: string) =>
      createHmac('sha256', 'rzp_webhook_secret').update(raw).digest('hex') ===
      signature,
  };
  return { service, created };
}

async function newAccount() {
  const phone = uniqueIndianMobile('7');
  const id = await ensureAccount(phone, 'Coupon Tester');
  await db().execute(
    sql`update accounts set email = ${`${id}@example.test`} where id = ${id}::uuid`,
  );
  return id;
}

async function proPlan() {
  const [plan] = await db()
    .select()
    .from(subscriptionPlans)
    .where(eq(subscriptionPlans.plan, 'pro'))
    .limit(1);
  if (!plan) throw new Error('pro plan not seeded');
  return plan;
}

async function newCoupon(overrides: Partial<typeof coupons.$inferInsert> = {}) {
  const [row] = await db()
    .insert(coupons)
    .values({
      code: `T${randomUUID().slice(0, 8).toUpperCase()}`,
      discountValue: '25',
      perAccountLimit: 1,
      ...overrides,
    })
    .returning();
  if (!row) throw new Error('coupon insert failed');
  return row;
}

function webhookFor(orderId: string, paymentId: string) {
  const raw = JSON.stringify({
    event: 'payment.captured',
    payload: { payment: { entity: { id: paymentId, order_id: orderId } } },
  });
  const signature = createHmac('sha256', 'rzp_webhook_secret')
    .update(raw)
    .digest('hex');
  return { raw, signature, payload: JSON.parse(raw) };
}

async function redemptionsFor(couponId: string) {
  return db()
    .select()
    .from(couponRedemptions)
    .where(eq(couponRedemptions.couponId, couponId));
}

describe.skipIf(!TEST_DB)('Coupons at checkout (integration)', () => {
  afterAll(async () => {
    await closeDatabase();
  });

  let plan: Awaited<ReturnType<typeof proPlan>>;
  beforeAll(async () => {
    plan = await proPlan();
  });

  test('preview and checkout agree; Razorpay is charged the discounted amount', async () => {
    const accountId = await newAccount();
    const coupon = await newCoupon();
    const { service, created } = makeService();

    const preview = await service.previewCoupon({
      accountId,
      planId: plan.id,
      code: coupon.code.toLowerCase(), // case-insensitive
    });
    expect(preview.valid).toBe(true);
    if (!preview.valid) return;

    const order = await service.createOrder({
      accountId,
      planId: plan.id,
      couponCode: coupon.code,
    });
    expect(order.amount).toBe(preview.payablePaise);
    expect(created[0]?.amountPaise).toBe(preview.payablePaise);
    expect(order.couponCode).toBe(coupon.code);
    expect(
      Number(order.originalAmount) - Number(order.discountAmount),
    ).toBeCloseTo(order.amount / 100, 2);

    const [payment] = await db()
      .select()
      .from(subscriptionPayments)
      .where(eq(subscriptionPayments.id, order.paymentUuid));
    expect(Number(payment?.amount)).toBeCloseTo(order.amount / 100, 2);
    expect(payment?.couponId).toBe(coupon.id);
  });

  test('abandoned checkout does not consume the coupon', async () => {
    const accountId = await newAccount();
    const coupon = await newCoupon({ usageLimit: 1 });
    const { service } = makeService();

    await service.createOrder({
      accountId,
      planId: plan.id,
      couponCode: coupon.code,
    });
    await service.createOrder({
      accountId,
      planId: plan.id,
      couponCode: coupon.code,
    });

    expect(await redemptionsFor(coupon.id)).toHaveLength(0);
    const again = await service.previewCoupon({
      accountId,
      planId: plan.id,
      code: coupon.code,
    });
    expect(again.valid).toBe(true);
  });

  test('verify records exactly one redemption; webhook replay is a no-op', async () => {
    const accountId = await newAccount();
    const coupon = await newCoupon();
    const { service } = makeService();

    const payId = `pay_verify_${randomUUID().slice(0, 8)}`;
    const order = await service.createOrder({
      accountId,
      planId: plan.id,
      couponCode: coupon.code,
    });

    await service.verifyPayment({
      accountId,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: payId,
      razorpaySignature: 'sig',
    });
    expect(await redemptionsFor(coupon.id)).toHaveLength(1);

    // Replays: verify again and two webhook deliveries.
    await service.verifyPayment({
      accountId,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: payId,
      razorpaySignature: 'sig',
    });
    const hook = webhookFor(order.razorpayOrderId, payId);
    await service.handleWebhook(hook.raw, hook.signature, hook.payload);
    await service.handleWebhook(hook.raw, hook.signature, hook.payload);

    const rows = await redemptionsFor(coupon.id);
    expect(rows).toHaveLength(1);
    expect(Number(rows[0]?.finalAmount)).toBeCloseTo(order.amount / 100, 2);
    expect(Number(rows[0]?.discountAmount)).toBeGreaterThan(0);
  });

  test('webhook-first activation also redeems once, and verify afterwards does not duplicate', async () => {
    const accountId = await newAccount();
    const coupon = await newCoupon();
    const { service } = makeService();
    const order = await service.createOrder({
      accountId,
      planId: plan.id,
      couponCode: coupon.code,
    });

    const hookPayId = `pay_hook_${randomUUID().slice(0, 8)}`;
    const hook = webhookFor(order.razorpayOrderId, hookPayId);
    await service.handleWebhook(hook.raw, hook.signature, hook.payload);
    await service.verifyPayment({
      accountId,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: hookPayId,
      razorpaySignature: 'sig',
    });
    expect(await redemptionsFor(coupon.id)).toHaveLength(1);
  });

  test('per-account limit blocks the second purchase but not other accounts', async () => {
    const first = await newAccount();
    const second = await newAccount();
    const coupon = await newCoupon({ perAccountLimit: 1 });
    const { service } = makeService();

    const order = await service.createOrder({
      accountId: first,
      planId: plan.id,
      couponCode: coupon.code,
    });
    await service.verifyPayment({
      accountId: first,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: `pay_${randomUUID().slice(0, 8)}`,
      razorpaySignature: 'sig',
    });

    await expect(
      service.createOrder({
        accountId: first,
        planId: plan.id,
        couponCode: coupon.code,
      }),
    ).rejects.toMatchObject({ code: 'COUPON_ACCOUNT_LIMIT_REACHED' });
    const ok = await service.createOrder({
      accountId: second,
      planId: plan.id,
      couponCode: coupon.code,
    });
    expect(ok.couponCode).toBe(coupon.code);
  });

  test('total usage limit blocks after enough paid redemptions', async () => {
    const a = await newAccount();
    const b = await newAccount();
    const coupon = await newCoupon({ usageLimit: 1, perAccountLimit: null });
    const { service } = makeService();
    const order = await service.createOrder({
      accountId: a,
      planId: plan.id,
      couponCode: coupon.code,
    });
    await service.verifyPayment({
      accountId: a,
      paymentUuid: order.paymentUuid,
      razorpayOrderId: order.razorpayOrderId,
      razorpayPaymentId: `pay_${randomUUID().slice(0, 8)}`,
      razorpaySignature: 'sig',
    });
    await expect(
      service.createOrder({
        accountId: b,
        planId: plan.id,
        couponCode: coupon.code,
      }),
    ).rejects.toMatchObject({ code: 'COUPON_USAGE_LIMIT_REACHED' });
  });

  test('expired, inactive, unknown and wrong-plan coupons are rejected at checkout', async () => {
    const accountId = await newAccount();
    const { service } = makeService();
    const expired = await newCoupon({ validTo: new Date(Date.now() - 1000) });
    const inactive = await newCoupon({ isActive: false });
    const otherPlan = await newCoupon({ applicablePlanIds: [randomUUID()] });

    const attempt = (code: string) =>
      service.createOrder({ accountId, planId: plan.id, couponCode: code });
    await expect(attempt(expired.code)).rejects.toMatchObject({
      code: 'COUPON_EXPIRED',
    });
    await expect(attempt(inactive.code)).rejects.toMatchObject({
      code: 'COUPON_INACTIVE',
    });
    await expect(attempt(otherPlan.code)).rejects.toMatchObject({
      code: 'COUPON_PLAN_NOT_APPLICABLE',
    });
    await expect(attempt('NOPE-NOPE')).rejects.toMatchObject({
      code: 'COUPON_NOT_FOUND',
    });
  });

  test('checkout without a coupon charges catalogue price', async () => {
    const accountId = await newAccount();
    const { service, created } = makeService();
    const order = await service.createOrder({ accountId, planId: plan.id });
    expect(order.couponCode).toBeNull();
    expect(created[0]?.amountPaise).toBe(Math.round(Number(plan.price) * 100));
  });

  test('validate endpoint answers 200 with a preview or a clear reason, and requires auth', async () => {
    const app = await createTestApp();
    try {
      const accountId = await newAccount();
      const coupon = await newCoupon({ discountValue: '10' });
      const token = app.jwt.sign({
        account_id: accountId,
        phone: '+910000000000',
      });
      const call = (body: unknown, auth = true) =>
        app.inject({
          method: 'POST',
          url: '/api/v1/subscription/coupons/validate',
          headers: auth ? { authorization: `Bearer ${token}` } : {},
          payload: body as object,
        });

      expect(
        (await call({ planId: plan.id, code: coupon.code }, false)).statusCode,
      ).toBe(401);

      const ok = (
        await call({ planId: plan.id, code: coupon.code.toLowerCase() })
      ).json();
      expect(ok.data.valid).toBe(true);
      const list = Math.round(Number(plan.price) * 100);
      expect(ok.data.payablePaise).toBe(list - Math.round(list / 10));

      const bad = (
        await call({ planId: plan.id, code: 'NO-SUCH-CODE' })
      ).json();
      expect(bad.data).toMatchObject({ valid: false, reason: 'NOT_FOUND' });
      expect((await call({ planId: 'not-a-uuid', code: 'X' })).statusCode).toBe(
        400,
      );
    } finally {
      await app.close();
    }
  });
});
