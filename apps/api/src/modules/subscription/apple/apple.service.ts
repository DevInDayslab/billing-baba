import type {
  JWSRenewalInfoDecodedPayload,
  JWSTransactionDecodedPayload,
} from '@apple/app-store-server-library';
import { and, desc, eq, ne, sql } from 'drizzle-orm';
import type { FastifyBaseLogger } from 'fastify';
import type { AppleConfig } from '../../../config/app_config';
import type { Database } from '../../../db/client';
import { ReferralService } from '../../referrals/referral.service';
import {
  accounts,
  subscriptionHistory,
  subscriptionPayments,
  subscriptionPlans,
  subscriptionProviderEvents,
  subscriptions,
} from '../../../db/schema';
import { AppError } from '../../../shared/errors/app-error';
import { SUBSCRIPTION_HISTORY_EVENTS } from '../subscription.constants';
import { SubscriptionRepository } from '../subscription.repository';
import { type AppleState, deriveAppleState, isEntitled } from './apple-state';
import type { AppleVerifier } from './apple-verifier';

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Tx = Parameters<Parameters<Database['transaction']>[0]>[0];

export type ApplyResult = {
  applied: boolean;
  reason?:
    | 'unbound'
    | 'unknown_product'
    | 'stale'
    | 'no_transaction'
    | 'ignored';
  accountId?: string;
  subscriptionId?: string;
  state?: AppleState;
};

export type AppleVerifyResponse = {
  entitled: boolean;
  plan: 'pro' | 'no_plan';
  expiresAt: string | null;
  providerStatus: string;
  autoRenew: boolean | null;
  environment: string | null;
};

export type AppleNotificationResult = {
  duplicate: boolean;
  type: string;
  subtype: string | null;
  outcome: string;
};

type ApplyInput = {
  /** Authenticated account (client verify/restore); undefined for notifications. */
  accountId?: string;
  transaction: JWSTransactionDecodedPayload;
  renewalInfo?: JWSRenewalInfoDecodedPayload | null;
  notificationType?: string | null;
  subtype?: string | null;
  now: Date;
};

/** The stored subscription expressed as an [AppleState]. */
function currentState(row: typeof subscriptions.$inferSelect): AppleState {
  return {
    status: row.status as AppleState['status'],
    providerStatus: (row.providerStatus ??
      'expired') as AppleState['providerStatus'],
    effectiveExpiry: row.expiresAt,
    graceExpiresAt: row.graceExpiresAt,
    autoRenew: row.autoRenew,
    refundedAt: row.refundedAt,
    cancelledAt: row.cancelledAt,
  };
}

export class AppleSubscriptionService {
  constructor(
    private readonly deps: {
      db: Database;
      config: AppleConfig;
      verifier: AppleVerifier;
      logger?: FastifyBaseLogger;
      now?: () => Date;
    },
  ) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  /** Apple product id → catalog `durationDays`; also used by GET /plans. */
  productIdForDuration(durationDays: number): string | null {
    for (const [productId, days] of Object.entries(
      this.deps.config.productPlanMap,
    )) {
      if (days === durationDays) return productId;
    }
    return null;
  }

  /**
   * Blocks buying on Apple while another provider's plan is still active
   * (prevents being charged twice for the same plan).
   */
  async eligibility(
    accountId: string,
  ): Promise<{ eligible: boolean; reason: string | null }> {
    const rows = await this.deps.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.status, 'active'),
          eq(subscriptions.provider, 'razorpay'),
        ),
      )
      .orderBy(desc(subscriptions.createdAt))
      .limit(1);
    const active = rows[0];
    if (active?.expiresAt && active.expiresAt > this.now()) {
      return {
        eligible: false,
        reason:
          'Your plan is already active through another payment method. ' +
          'You can renew on iOS after it expires.',
      };
    }
    return { eligible: true, reason: null };
  }

  /** Verifies a StoreKit signed transaction and applies it to the account. */
  async verifyTransaction(
    accountId: string,
    signedTransaction: string,
  ): Promise<AppleVerifyResponse> {
    const transaction =
      await this.deps.verifier.verifyTransaction(signedTransaction);
    const result = await this.deps.db.transaction((tx) =>
      this.applyTransaction(tx, {
        accountId,
        transaction,
        now: this.now(),
      }),
    );
    if (!result.applied || !result.state) {
      throw new AppError(
        'APPLE_TRANSACTION_REJECTED',
        result.reason === 'unknown_product'
          ? 'This product is not available for purchase'
          : 'This purchase could not be applied to your account',
        400,
      );
    }
    return this.toResponse(result.state, transaction);
  }

  /**
   * Restore: apply every verified transaction the device reports. Each is
   * independent; failures are counted, not fatal.
   */
  async restore(
    accountId: string,
    signedTransactions: string[],
  ): Promise<{ restored: number; failed: number; entitled: boolean }> {
    let restored = 0;
    let failed = 0;
    let entitled = false;
    const decoded: JWSTransactionDecodedPayload[] = [];
    for (const signed of signedTransactions) {
      try {
        decoded.push(await this.deps.verifier.verifyTransaction(signed));
      } catch {
        failed += 1;
      }
    }
    // Oldest first so the newest transaction decides the final state.
    decoded.sort((a, b) => (a.purchaseDate ?? 0) - (b.purchaseDate ?? 0));
    for (const transaction of decoded) {
      try {
        const result = await this.deps.db.transaction((tx) =>
          this.applyTransaction(tx, {
            accountId,
            transaction,
            now: this.now(),
          }),
        );
        if (result.applied) {
          restored += 1;
          if (result.state && isEntitled(result.state, this.now())) {
            entitled = true;
          }
        } else {
          failed += 1;
        }
      } catch (error) {
        if (error instanceof AppError && error.statusCode === 409) {
          throw error;
        }
        failed += 1;
      }
    }
    return { restored, failed, entitled };
  }

  /** App Store Server Notifications V2. Idempotent on notificationUUID. */
  async handleNotification(
    signedPayload: string,
  ): Promise<AppleNotificationResult> {
    const decoded = await this.deps.verifier.verifyNotification(signedPayload);
    const type = String(decoded.notificationType ?? '');
    const subtype = decoded.subtype ? String(decoded.subtype) : null;
    const eventId = decoded.notificationUUID;
    if (!eventId || !type) {
      throw new AppError(
        'APPLE_NOTIFICATION_INVALID',
        'Malformed payload',
        400,
      );
    }

    const signedTx = decoded.data?.signedTransactionInfo;
    const signedRenewal = decoded.data?.signedRenewalInfo;
    const transaction = signedTx
      ? await this.deps.verifier.verifyTransaction(signedTx)
      : null;
    const renewalInfo = signedRenewal
      ? await this.deps.verifier.verifyRenewalInfo(signedRenewal)
      : null;

    return this.deps.db.transaction(async (tx) => {
      const inserted = await tx
        .insert(subscriptionProviderEvents)
        .values({
          provider: 'apple',
          eventId,
          eventType: type,
          subtype,
          originalTransactionId: transaction?.originalTransactionId ?? null,
          environment: decoded.data?.environment
            ? String(decoded.data.environment)
            : null,
          payload: {
            notificationType: type,
            subtype,
            signedDate: decoded.signedDate ?? null,
            transactionId: transaction?.transactionId ?? null,
            productId: transaction?.productId ?? null,
          },
        })
        .onConflictDoNothing({
          target: [
            subscriptionProviderEvents.provider,
            subscriptionProviderEvents.eventId,
          ],
        })
        .returning({ id: subscriptionProviderEvents.id });

      if (inserted.length === 0) {
        return { duplicate: true, type, subtype, outcome: 'duplicate' };
      }

      let outcome = 'ignored';
      if (transaction) {
        const result = await this.applyTransaction(tx, {
          transaction,
          renewalInfo,
          notificationType: type,
          subtype,
          now: this.now(),
        });
        outcome = result.applied ? 'applied' : (result.reason ?? 'ignored');
      }

      await tx
        .update(subscriptionProviderEvents)
        .set({ outcome, processedAt: this.now() })
        .where(eq(subscriptionProviderEvents.id, inserted[0]?.id ?? ''));

      return { duplicate: false, type, subtype, outcome };
    });
  }

  private toResponse(
    state: AppleState,
    transaction: JWSTransactionDecodedPayload,
  ): AppleVerifyResponse {
    const entitled = isEntitled(state, this.now());
    return {
      entitled,
      plan: entitled ? 'pro' : 'no_plan',
      expiresAt: state.effectiveExpiry?.toISOString() ?? null,
      providerStatus: state.providerStatus,
      autoRenew: state.autoRenew,
      environment: transaction.environment
        ? String(transaction.environment)
        : null,
    };
  }

  private async applyTransaction(
    tx: Tx,
    input: ApplyInput,
  ): Promise<ApplyResult> {
    const { transaction, now } = input;
    const originalId = transaction.originalTransactionId;
    const transactionId = transaction.transactionId;
    const productId = transaction.productId;
    if (!originalId || !transactionId || !productId) {
      return { applied: false, reason: 'no_transaction' };
    }

    const durationDays = this.deps.config.productPlanMap[productId];
    if (!durationDays) {
      this.deps.logger?.warn({ productId }, 'apple: unknown product id');
      return { applied: false, reason: 'unknown_product' };
    }

    // Serialise everything for one Apple subscription (verify, restore and
    // notifications can race).
    await tx.execute(
      sql`select pg_advisory_xact_lock(hashtext(${`apple:${originalId}`}))`,
    );

    const [existing] = await tx
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.provider, 'apple'),
          eq(subscriptions.providerSubscriptionId, originalId),
        ),
      )
      .limit(1);

    const token = transaction.appAccountToken?.toLowerCase();
    let accountId: string | null = null;
    if (input.accountId) {
      // A token of an account that no longer exists (deleted, then signed up
      // again) must not lock the buyer out of the subscription they pay for.
      if (
        token &&
        token !== input.accountId.toLowerCase() &&
        (await this.accountExists(tx, token))
      ) {
        throw new AppError(
          'APPLE_ACCOUNT_MISMATCH',
          'This purchase belongs to a different Billing Baba account',
          403,
        );
      }
      if (existing?.accountId && existing.accountId !== input.accountId) {
        throw new AppError(
          'APPLE_SUBSCRIPTION_OWNED_BY_OTHER',
          'This Apple subscription is already linked to another Billing Baba account',
          409,
        );
      }
      accountId = input.accountId;
    } else if (existing?.accountId) {
      accountId = existing.accountId;
    } else if (token && (await this.accountExists(tx, token))) {
      accountId = token;
    }
    if (!accountId) {
      return { applied: false, reason: 'unbound' };
    }

    const txExpires = transaction.expiresDate
      ? new Date(transaction.expiresDate)
      : null;
    const isRevocation =
      Boolean(transaction.revocationDate) ||
      input.notificationType === 'REFUND' ||
      input.notificationType === 'REVOKE';

    const [payment] = await tx
      .select({
        id: subscriptionPayments.id,
        status: subscriptionPayments.paymentStatus,
      })
      .from(subscriptionPayments)
      .where(
        and(
          eq(subscriptionPayments.provider, 'apple'),
          eq(subscriptionPayments.providerTransactionId, transactionId),
        ),
      )
      .limit(1);
    const refundReversed = input.notificationType === 'REFUND_REVERSED';

    // An older transaction (an out-of-order EXPIRED, or the app re-sending a
    // previous period) must not downgrade a newer state. A refunded
    // transaction replayed from before the refund must not restore access.
    const olderPeriod =
      existing?.periodExpiresAt != null &&
      txExpires !== null &&
      txExpires < existing.periodExpiresAt;
    const replayedRefund = payment?.status === 'refunded' && !refundReversed;
    if (existing && !isRevocation && (olderPeriod || replayedRefund)) {
      if (input.notificationType) {
        return { applied: false, reason: 'stale', accountId };
      }
      // The app only needs to know the current state so it can finish the
      // transaction: report it and change nothing.
      return {
        applied: true,
        accountId,
        subscriptionId: existing.id,
        state: currentState(existing),
      };
    }

    const [catalog] = await tx
      .select()
      .from(subscriptionPlans)
      .where(
        and(
          eq(subscriptionPlans.plan, 'pro'),
          eq(subscriptionPlans.durationDays, durationDays),
          eq(subscriptionPlans.isActive, true),
        ),
      )
      .limit(1);
    if (!catalog) {
      throw new AppError('INVALID_PLAN', 'Plan catalog entry missing', 500);
    }

    const state = deriveAppleState({
      transaction,
      renewalInfo: input.renewalInfo,
      notificationType: input.notificationType,
      subtype: input.subtype,
      now,
    });
    const environment = transaction.environment
      ? String(transaction.environment)
      : null;
    const expiresAt = state.effectiveExpiry ?? txExpires;

    const values = {
      accountId,
      plan: 'pro' as const,
      planCatalogId: catalog.id,
      status: state.status,
      expiresAt,
      provider: 'apple',
      providerSubscriptionId: originalId,
      providerProductId: productId,
      providerStatus: state.providerStatus,
      autoRenew: state.autoRenew ?? existing?.autoRenew ?? true,
      environment,
      lastVerifiedAt: now,
      graceExpiresAt: state.graceExpiresAt,
      periodExpiresAt: txExpires ?? existing?.periodExpiresAt ?? null,
      refundedAt: refundReversed
        ? null
        : (state.refundedAt ?? existing?.refundedAt ?? null),
      cancelledAt: state.cancelledAt ?? existing?.cancelledAt ?? null,
      updatedAt: now,
    };

    let subscriptionId: string;
    if (existing) {
      await tx
        .update(subscriptions)
        .set(values)
        .where(eq(subscriptions.id, existing.id));
      subscriptionId = existing.id;
    } else {
      const [created] = await tx
        .insert(subscriptions)
        .values({
          ...values,
          startsAt: new Date(
            transaction.originalPurchaseDate ??
              transaction.purchaseDate ??
              now.getTime(),
          ),
        })
        .returning({ id: subscriptions.id });
      if (!created) {
        throw new AppError(
          'SUBSCRIPTION_CREATE_FAILED',
          'Could not save subscription',
          500,
        );
      }
      subscriptionId = created.id;
    }

    // One payment row per Apple transactionId (idempotent).
    const isNewTransaction = !payment;
    if (isNewTransaction) {
      const [insertedPayment] = await tx
        .insert(subscriptionPayments)
        .values({
        accountId,
        subscriptionId,
        plan: 'pro',
        planCatalogId: catalog.id,
        amount: String((transaction.price ?? 0) / 1000),
        currency: transaction.currency ?? 'INR',
        provider: 'apple',
        providerTransactionId: transactionId,
        productId,
        environment,
        paymentStatus: isRevocation ? 'refunded' : 'paid',
        paidAt: new Date(transaction.purchaseDate ?? now.getTime()),
      })
        .returning({ id: subscriptionPayments.id });
      if (!isRevocation && insertedPayment) {
        // First paid purchase of a referred customer rewards their referrer.
        await ReferralService.onPaidPurchase(
          tx as unknown as Database,
          accountId,
          insertedPayment.id,
        );
      }
    } else if (isRevocation || refundReversed) {
      await tx
        .update(subscriptionPayments)
        .set({ paymentStatus: isRevocation ? 'refunded' : 'paid' })
        .where(eq(subscriptionPayments.id, payment.id));
    }

    // Superseded Apple subscriptions of this account (e.g. re-subscribed on a
    // different Apple ID) are closed; other providers are left untouched.
    await tx
      .update(subscriptions)
      .set({ status: 'expired', providerStatus: 'expired', updatedAt: now })
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.provider, 'apple'),
          eq(subscriptions.status, 'active'),
          ne(subscriptions.id, subscriptionId),
        ),
      );

    await this.syncAccountPlan(tx, accountId, state, now);

    if (isNewTransaction || isRevocation || existing?.status !== state.status) {
      const oldPlan = existing?.status === 'active' ? 'pro' : 'no_plan';
      const newPlan = isEntitled(state, now) ? 'pro' : 'no_plan';
      const event = isRevocation
        ? SUBSCRIPTION_HISTORY_EVENTS.CANCELLED
        : state.status === 'expired'
          ? SUBSCRIPTION_HISTORY_EVENTS.EXPIRED
          : existing
            ? SUBSCRIPTION_HISTORY_EVENTS.RENEWED
            : SUBSCRIPTION_HISTORY_EVENTS.PURCHASED;
      await tx.insert(subscriptionHistory).values({
        accountId,
        oldPlan,
        newPlan,
        event,
        metadata: {
          provider: 'apple',
          originalTransactionId: originalId,
          transactionId,
          productId,
          notificationType: input.notificationType ?? null,
          subtype: input.subtype ?? null,
          providerStatus: state.providerStatus,
        },
      });
    }

    return { applied: true, accountId, subscriptionId, state };
  }

  private async accountExists(tx: Tx, accountId: string): Promise<boolean> {
    if (!UUID_RE.test(accountId)) return false;
    const [row] = await tx
      .select({ id: accounts.id })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    return row !== undefined;
  }

  /**
   * Recomputes the account-level plan from every active subscription so Apple
   * and Razorpay entitlements coexist (latest expiry wins).
   */
  private async syncAccountPlan(
    tx: Tx,
    accountId: string,
    _state: AppleState,
    now: Date,
  ): Promise<void> {
    const active = await tx
      .select({ expiresAt: subscriptions.expiresAt })
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.status, 'active'),
        ),
      );
    let latest: Date | null = null;
    for (const row of active) {
      if (
        row.expiresAt &&
        row.expiresAt > now &&
        (!latest || row.expiresAt > latest)
      ) {
        latest = row.expiresAt;
      }
    }

    const repo = new SubscriptionRepository(tx as unknown as Database);
    const plan = latest ? ('pro' as const) : ('no_plan' as const);
    const next = {
      currentPlan: plan,
      planStatus: 'active' as const,
      planExpiresAt: latest,
    };
    await repo.updateAccountPlan({ accountId, ...next });
    await repo.syncOwnedBusinessPlansFromAccount({ accountId, ...next });
  }
}
