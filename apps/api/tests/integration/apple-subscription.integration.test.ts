/**
 * Apple subscription integration tests. They need a database that has migration
 * 0080 applied, so they only run when TEST_DATABASE_URL is set (never against
 * the DB in .env):
 *   TEST_DATABASE_URL=postgres://… JWT_SECRET=… bun test tests/integration/apple-subscription.integration.test.ts
 */

import { afterAll, describe, expect, test } from 'bun:test';
import { randomUUID } from 'node:crypto';

const TEST_DB = process.env.TEST_DATABASE_URL;
if (TEST_DB) {
  process.env.DATABASE_URL = TEST_DB;
}

import type {
  JWSRenewalInfoDecodedPayload,
  JWSTransactionDecodedPayload,
  ResponseBodyV2DecodedPayload,
} from '@apple/app-store-server-library';
import { and, eq, sql } from 'drizzle-orm';
import type { AppleConfig } from '../../src/config/app_config';
import { loadAppConfig } from '../../src/config/app_config';
import { closeDatabase, getDb } from '../../src/db/client';
import {
  accounts,
  subscriptionPayments,
  subscriptionProviderEvents,
  subscriptions,
} from '../../src/db/schema';
import { purgeAccountData } from '../../src/modules/auth/account-purge';
import { AppleSubscriptionService } from '../../src/modules/subscription/apple/apple.service';
import type { AppleVerifier } from '../../src/modules/subscription/apple/apple-verifier';
import { SubscriptionService } from '../../src/modules/subscription/subscription.service';
import { AccountEntitlementService } from '../../src/shared/entitlements/account-entitlement.service';
import { uniqueIndianMobile } from '../helpers/app';
import { ensureAccount } from '../helpers/auth-session';

const DAY = 24 * 60 * 60 * 1000;
const config: AppleConfig = {
  bundleId: 'com.billingbaba.app',
  productPlanMap: { 'bb.pro.1m': 30, 'bb.pro.1y': 365 },
};

/** Fake verifier: "signed" values are base64(JSON) of the decoded payload. */
const sign = (payload: unknown) =>
  `fake.${Buffer.from(JSON.stringify(payload)).toString('base64')}.sig`;
const unsign = (signed: string) => {
  if (!signed.startsWith('fake.')) throw new Error('bad signature');
  return JSON.parse(
    Buffer.from(signed.split('.')[1] as string, 'base64').toString(),
  );
};
const verifier: AppleVerifier = {
  verifyTransaction: async (s) => unsign(s) as JWSTransactionDecodedPayload,
  verifyRenewalInfo: async (s) => unsign(s) as JWSRenewalInfoDecodedPayload,
  verifyNotification: async (s) => unsign(s) as ResponseBodyV2DecodedPayload,
};

let clock = new Date();
function service() {
  const db = getDb();
  if (!db) throw new Error('no db');
  return new AppleSubscriptionService({
    db,
    config,
    verifier,
    now: () => clock,
  });
}

function txPayload(
  accountId: string,
  original: string,
  o: Partial<JWSTransactionDecodedPayload> = {},
) {
  return {
    originalTransactionId: original,
    transactionId: `${original}-${randomUUID().slice(0, 8)}`,
    productId: 'bb.pro.1m',
    appAccountToken: accountId,
    environment: 'Sandbox',
    currency: 'INR',
    price: 1000000,
    purchaseDate: clock.getTime(),
    originalPurchaseDate: clock.getTime(),
    expiresDate: clock.getTime() + 30 * DAY,
    ...o,
  };
}

function notification(
  type: string,
  transaction: unknown,
  extra: { subtype?: string; renewal?: unknown; uuid?: string } = {},
) {
  return sign({
    notificationType: type,
    subtype: extra.subtype,
    notificationUUID: extra.uuid ?? randomUUID(),
    signedDate: clock.getTime(),
    data: {
      environment: 'Sandbox',
      signedTransactionInfo: sign(transaction),
      signedRenewalInfo: extra.renewal ? sign(extra.renewal) : undefined,
    },
  });
}

async function newAccount() {
  return ensureAccount(uniqueIndianMobile('6'), 'Apple Test');
}

async function accountPlan(accountId: string) {
  const db = getDb()!;
  const [row] = await db
    .select({ plan: accounts.currentPlan, expires: accounts.planExpiresAt })
    .from(accounts)
    .where(eq(accounts.id, accountId));
  return row;
}

async function paymentCount(original: string) {
  const db = getDb()!;
  const rows = await db
    .select({ id: subscriptionPayments.id })
    .from(subscriptionPayments)
    .innerJoin(
      subscriptions,
      eq(subscriptions.id, subscriptionPayments.subscriptionId),
    )
    .where(eq(subscriptions.providerSubscriptionId, original));
  return rows.length;
}

describe.skipIf(!TEST_DB)('Apple subscriptions (integration)', () => {
  afterAll(async () => {
    await closeDatabase();
  });

  test('verify: grants Pro, records Apple identity, and is idempotent', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const tx = txPayload(accountId, original);

    const first = await service().verifyTransaction(accountId, sign(tx));
    expect(first.entitled).toBe(true);
    expect(first.plan).toBe('pro');

    await service().verifyTransaction(accountId, sign(tx));
    expect(await paymentCount(original)).toBe(1);

    const plan = await accountPlan(accountId);
    expect(plan?.plan).toBe('pro');

    const ent =
      await AccountEntitlementService.fromGlobalDb().getAccountEntitlements(
        accountId,
      );
    expect(ent.licensed).toBe(true);
    expect(ent.provider).toBe('apple');
    expect(ent.environment).toBe('Sandbox');
  });

  test('verify: rejects a purchase made for a different account', async () => {
    clock = new Date();
    const a = await newAccount();
    const b = await newAccount();
    const tx = txPayload(a, `o-${randomUUID().slice(0, 8)}`);
    await expect(
      service().verifyTransaction(b, sign(tx)),
    ).rejects.toMatchObject({ code: 'APPLE_ACCOUNT_MISMATCH' });
  });

  test('verify: an Apple subscription cannot be claimed by a second account', async () => {
    clock = new Date();
    const a = await newAccount();
    const b = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    await service().verifyTransaction(a, sign(txPayload(a, original)));
    // Restore on another account, token-less (older purchase).
    const stolen = txPayload(a, original, { appAccountToken: undefined });
    await expect(
      service().verifyTransaction(b, sign(stolen)),
    ).rejects.toMatchObject({ code: 'APPLE_SUBSCRIPTION_OWNED_BY_OTHER' });
  });

  test('rejects invalid signatures and unknown products', async () => {
    const accountId = await newAccount();
    await expect(
      service().verifyTransaction(accountId, 'not-a-jws-at-all-1234567890'),
    ).rejects.toBeDefined();
    const tx = txPayload(accountId, `o-${randomUUID().slice(0, 8)}`, {
      productId: 'other.product',
    });
    await expect(
      service().verifyTransaction(accountId, sign(tx)),
    ).rejects.toMatchObject({ code: 'APPLE_TRANSACTION_REJECTED' });
  });

  test('renewal extends access; duplicate notificationUUID changes nothing', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    await service().verifyTransaction(
      accountId,
      sign(txPayload(accountId, original)),
    );

    const renewed = txPayload(accountId, original, {
      purchaseDate: clock.getTime() + 30 * DAY,
      expiresDate: clock.getTime() + 60 * DAY,
    });
    const uuid = randomUUID();
    const signed = notification('DID_RENEW', renewed, { uuid });

    const first = await service().handleNotification(signed);
    expect(first.duplicate).toBe(false);
    expect(first.outcome).toBe('applied');
    const afterFirst = await accountPlan(accountId);
    expect(afterFirst?.expires?.getTime()).toBe(clock.getTime() + 60 * DAY);
    expect(await paymentCount(original)).toBe(2);

    const second = await service().handleNotification(signed);
    expect(second.duplicate).toBe(true);
    expect(await paymentCount(original)).toBe(2);

    const db = getDb()!;
    const events = await db
      .select()
      .from(subscriptionProviderEvents)
      .where(
        and(
          eq(subscriptionProviderEvents.provider, 'apple'),
          eq(subscriptionProviderEvents.eventId, uuid),
        ),
      );
    expect(events).toHaveLength(1);
  });

  test('expiration notification removes Pro', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const tx = txPayload(accountId, original, {
      expiresDate: clock.getTime() + 1000,
    });
    await service().verifyTransaction(accountId, sign(tx));

    clock = new Date(clock.getTime() + 2 * DAY);
    await service().handleNotification(
      notification('EXPIRED', tx, { subtype: 'VOLUNTARY' }),
    );
    expect((await accountPlan(accountId))?.plan).toBe('no_plan');
  });

  test('refund revokes access immediately and marks the payment refunded', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const tx = txPayload(accountId, original);
    await service().verifyTransaction(accountId, sign(tx));

    await service().handleNotification(
      notification('REFUND', { ...tx, revocationDate: clock.getTime() }),
    );
    expect((await accountPlan(accountId))?.plan).toBe('no_plan');
    const db = getDb()!;
    const [sub] = await db
      .select()
      .from(subscriptions)
      .where(eq(subscriptions.providerSubscriptionId, original));
    expect(sub?.status).toBe('cancelled');
    expect(sub?.refundedAt).not.toBeNull();
    const [pay] = await db
      .select()
      .from(subscriptionPayments)
      .where(eq(subscriptionPayments.subscriptionId, sub!.id));
    expect(pay?.paymentStatus).toBe('refunded');
  });

  test('grace period keeps access; billing retry without grace does not', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const tx = txPayload(accountId, original, {
      expiresDate: clock.getTime() + 1000,
    });
    await service().verifyTransaction(accountId, sign(tx));

    // The period ends and the renewal charge fails.
    clock = new Date(clock.getTime() + DAY);
    await service().handleNotification(
      notification('DID_FAIL_TO_RENEW', tx, {
        subtype: 'GRACE_PERIOD',
        renewal: { gracePeriodExpiresDate: clock.getTime() + 15 * DAY },
      }),
    );
    expect((await accountPlan(accountId))?.plan).toBe('pro');

    // Grace ends without payment: billing retry, no entitlement.
    await service().handleNotification(
      notification('GRACE_PERIOD_EXPIRED', tx),
    );
    expect((await accountPlan(accountId))?.plan).toBe('no_plan');
  });

  test('stale out-of-order notification does not downgrade a newer period', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const old = txPayload(accountId, original, {
      expiresDate: clock.getTime() + 1000,
    });
    await service().verifyTransaction(accountId, sign(old));
    const renewed = txPayload(accountId, original, {
      expiresDate: clock.getTime() + 60 * DAY,
    });
    await service().handleNotification(notification('DID_RENEW', renewed));

    const result = await service().handleNotification(
      notification('EXPIRED', old),
    );
    expect(result.outcome).toBe('stale');
    expect((await accountPlan(accountId))?.plan).toBe('pro');
  });

  test('notification for an unbound subscription is recorded but ignored', async () => {
    clock = new Date();
    const tx = txPayload(randomUUID(), `o-${randomUUID().slice(0, 8)}`);
    const result = await service().handleNotification(
      notification('DID_RENEW', tx),
    );
    expect(result.outcome).toBe('unbound');
  });

  test('restore applies the newest transaction and reports entitlement', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const older = txPayload(accountId, original, {
      purchaseDate: clock.getTime() - 40 * DAY,
      expiresDate: clock.getTime() - 10 * DAY,
    });
    const newest = txPayload(accountId, original);
    const result = await service().restore(accountId, [
      sign(newest),
      sign(older),
      'garbage-not-signed-1234567890',
    ]);
    expect(result.entitled).toBe(true);
    expect(result.failed).toBe(1);
    expect((await accountPlan(accountId))?.plan).toBe('pro');
  });

  test('provider conflict: Razorpay checkout is refused while Apple is active; Apple purchase refused while Razorpay is active', async () => {
    clock = new Date();
    const appleUser = await newAccount();
    await service().verifyTransaction(
      appleUser,
      sign(txPayload(appleUser, `o-${randomUUID().slice(0, 8)}`)),
    );
    const razorpay = new SubscriptionService(loadAppConfig());
    await expect(
      razorpay.createOrder({ accountId: appleUser, planId: randomUUID() }),
    ).rejects.toMatchObject({ code: 'PROVIDER_CONFLICT' });

    // Existing Razorpay entitlement keeps working and blocks Apple purchases.
    const rzpUser = await newAccount();
    const db = getDb()!;
    await db.insert(subscriptions).values({
      accountId: rzpUser,
      plan: 'pro',
      status: 'active',
      provider: 'razorpay',
      startsAt: new Date(),
      expiresAt: new Date(Date.now() + 30 * DAY),
    });
    await db
      .update(accounts)
      .set({
        currentPlan: 'pro',
        planStatus: 'active',
        planExpiresAt: new Date(Date.now() + 30 * DAY),
      })
      .where(eq(accounts.id, rzpUser));
    const ent =
      await AccountEntitlementService.fromGlobalDb().getAccountEntitlements(
        rzpUser,
      );
    expect(ent.licensed).toBe(true);
    expect(ent.provider).toBe('razorpay');
    expect((await service().eligibility(rzpUser)).eligible).toBe(false);
    expect((await service().eligibility(appleUser)).eligible).toBe(true);
  });

  test('an older period re-sent by the app does not downgrade a renewal', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const first = txPayload(accountId, original, {
      expiresDate: clock.getTime() + DAY,
    });
    await service().verifyTransaction(accountId, sign(first));
    const renewal = txPayload(accountId, original, {
      expiresDate: clock.getTime() + 31 * DAY,
    });
    await service().verifyTransaction(accountId, sign(renewal));

    clock = new Date(clock.getTime() + 2 * DAY);
    const replay = await service().verifyTransaction(accountId, sign(first));

    expect(replay.entitled).toBe(true);
    expect((await accountPlan(accountId))?.plan).toBe('pro');
  });

  test('a refunded transaction cannot be replayed to regain access', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const tx = txPayload(accountId, original);
    await service().verifyTransaction(accountId, sign(tx));
    await service().handleNotification(
      notification('REFUND', { ...tx, revocationDate: clock.getTime() }),
    );

    const replay = await service().verifyTransaction(accountId, sign(tx));

    expect(replay.entitled).toBe(false);
    expect((await accountPlan(accountId))?.plan).toBe('no_plan');
  });

  test('a subscription bought by a since-deleted account can be restored', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    const deletedAccount = randomUUID();

    const result = await service().restore(accountId, [
      sign(txPayload(deletedAccount, original)),
    ]);

    expect(result.entitled).toBe(true);
    expect((await accountPlan(accountId))?.plan).toBe('pro');
  });

  test('account deletion retains subscription records without the account link', async () => {
    clock = new Date();
    const accountId = await newAccount();
    const original = `o-${randomUUID().slice(0, 8)}`;
    await service().verifyTransaction(
      accountId,
      sign(txPayload(accountId, original)),
    );
    const db = getDb()!;
    await db.transaction((tx) => purgeAccountData(tx as never, accountId));

    const [sub] = await db
      .select()
      .from(subscriptions)
      .where(eq(subscriptions.providerSubscriptionId, original));
    expect(sub).toBeDefined();
    expect(sub?.accountId).toBeNull();
    expect(await paymentCount(original)).toBe(1);
    const left = await db.execute(
      sql`select 1 from accounts where id = ${accountId}::uuid`,
    );
    expect(Array.from(left)).toHaveLength(0);
  });
});
