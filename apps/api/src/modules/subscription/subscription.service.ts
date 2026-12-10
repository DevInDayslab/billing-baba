import type { FastifyBaseLogger } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import {
  AccountEntitlementService,
  isLicensedPlan,
} from '../../shared/entitlements/account-entitlement.service';
import { AppError } from '../../shared/errors/app-error';
import type { UserRole } from '../auth/auth.types';
import { CouponRepository } from '../coupons/coupon.repository';
import { paiseToRupeesString } from '../coupons/coupon.rules';
import { type CouponPreview, CouponService } from '../coupons/coupon.service';
import { ReferralService } from '../referrals/referral.service';
import { computePaidTermExpiry } from './paid-term';
import { RazorpayService } from './razorpay.service';
import {
  PLAN_DISPLAY_NAMES,
  PURCHASABLE_PLANS,
  RAZORPAY_WEBHOOK_EVENTS,
  SUBSCRIPTION_HISTORY_EVENTS,
} from './subscription.constants';
import type { DbExecutor } from './subscription.repository';
import { SubscriptionRepository } from './subscription.repository';
import type {
  AccountEntitlementsResponse,
  CreateOrderInput,
  CurrentSubscriptionResponse,
  PlanCatalogItem,
  SubscriptionHistoryItem,
  SubscriptionPlanCode,
  VerifyPaymentInput,
  VerifyPaymentResponse,
} from './subscription.types';

type WebhookPayload = {
  event?: string;
  payload?: {
    payment?: {
      entity?: {
        id?: string;
        order_id?: string;
        notes?: Record<string, string> | unknown[];
      };
    };
    order?: { entity?: { id?: string } };
    payment_link?: {
      entity?: { id?: string; reference_id?: string; order_id?: string };
    };
  };
};

function toIso(date: Date | null | undefined): string | null {
  return date ? date.toISOString() : null;
}

function remainingDays(expiresAt: Date | null | undefined): number | null {
  if (!expiresAt) {
    return null;
  }
  const diffMs = expiresAt.getTime() - Date.now();
  return Math.max(0, Math.ceil(diffMs / (1000 * 60 * 60 * 24)));
}

function priceToPaise(price: string): number {
  return Math.round(Number.parseFloat(price) * 100);
}

function resolvePurchaseEvent(
  oldPlan: SubscriptionPlanCode,
  newPlan: SubscriptionPlanCode,
): string {
  if (oldPlan === 'no_plan') {
    return SUBSCRIPTION_HISTORY_EVENTS.PURCHASED;
  }
  if (oldPlan === newPlan) {
    return SUBSCRIPTION_HISTORY_EVENTS.RENEWED;
  }
  return SUBSCRIPTION_HISTORY_EVENTS.PURCHASED;
}

function appleProductIdFor(
  config: AppConfig,
  durationDays: number,
): string | null {
  if (!config.apple) return null;
  for (const [productId, days] of Object.entries(config.apple.productPlanMap)) {
    if (days === durationDays) return productId;
  }
  return null;
}

export class SubscriptionService {
  private readonly razorpay: RazorpayService;

  constructor(readonly config: AppConfig) {
    this.razorpay = new RazorpayService(config);
  }

  private getRepository(): SubscriptionRepository {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    return new SubscriptionRepository(db);
  }

  async getPlans(): Promise<PlanCatalogItem[]> {
    const repo = this.getRepository();
    const rows = await repo.getPurchasablePlans();
    return rows.map((row) => ({
      id: row.id,
      plan: row.plan,
      name: row.name,
      price: row.price,
      durationDays: row.durationDays,
      isActive: row.isActive,
      appleProductId: appleProductIdFor(this.config, row.durationDays),
    }));
  }

  async getAccountEntitlements(
    accountId: string,
  ): Promise<AccountEntitlementsResponse> {
    return AccountEntitlementService.fromGlobalDb().getAccountEntitlements(
      accountId,
    );
  }

  async getCurrent(accountId: string): Promise<CurrentSubscriptionResponse> {
    const repo = this.getRepository();
    const account = await repo.getAccountById(accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    const activeSubscription =
      await repo.getActiveSubscriptionForAccount(accountId);
    const licensed = isLicensedPlan(
      account.currentPlan,
      account.planExpiresAt,
      account.planStatus,
    );

    return {
      plan: account.currentPlan,
      planName: PLAN_DISPLAY_NAMES[account.currentPlan] ?? account.currentPlan,
      status: account.planStatus,
      expiresAt: toIso(account.planExpiresAt),
      remainingDays: remainingDays(account.planExpiresAt),
      purchaseDate: toIso(activeSubscription?.startsAt),
      renewalDate: toIso(activeSubscription?.expiresAt),
      licensed,
    };
  }

  async getHistory(accountId: string): Promise<SubscriptionHistoryItem[]> {
    const repo = this.getRepository();
    const rows = await repo.getHistoryForAccount(accountId);
    return rows.map((row) => ({
      id: row.id,
      oldPlan: row.oldPlan,
      newPlan: row.newPlan,
      event: row.event,
      metadata: row.metadata ?? null,
      createdAt: row.createdAt.toISOString(),
    }));
  }

  async createOrder(input: CreateOrderInput, logger?: FastifyBaseLogger) {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }

    const repo = new SubscriptionRepository(db);

    // Conflict policy: never charge twice. While an Apple plan is active the
    // account is managed through Apple, so Razorpay checkout is refused.
    const activeSubscription = await repo.getActiveSubscriptionForAccount(
      input.accountId,
    );
    if (
      activeSubscription?.provider === 'apple' &&
      activeSubscription.expiresAt &&
      activeSubscription.expiresAt > new Date()
    ) {
      throw new AppError(
        'PROVIDER_CONFLICT',
        'Your plan is managed by Apple. Manage or renew it from your iPhone or iPad (Settings > Subscriptions).',
        409,
      );
    }

    const account = await repo.getAccountById(input.accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    const ownerName = account.name?.trim() || 'Customer';
    const businessEmail = account.email?.trim() ?? '';
    const businessPhone = account.phone?.trim() ?? '';
    if (!businessEmail || !businessPhone) {
      throw new AppError(
        'ACCOUNT_PROFILE_INCOMPLETE',
        'Please complete your profile (email and phone) before purchasing.',
        400,
      );
    }

    const catalogPlan = await repo.getPlanById(input.planId);
    if (
      !catalogPlan?.isActive ||
      catalogPlan.durationDays <= 0 ||
      !PURCHASABLE_PLANS.includes(
        catalogPlan.plan as (typeof PURCHASABLE_PLANS)[number],
      )
    ) {
      throw new AppError(
        'INVALID_PLAN',
        'Plan is not available for purchase',
        400,
      );
    }

    const listPricePaise = priceToPaise(catalogPlan.price);
    if (listPricePaise <= 0) {
      throw new AppError('INVALID_PLAN', 'Plan price is invalid', 400);
    }

    // Validated again here (not trusted from the preview call); the discounted
    // amount is what Razorpay is asked to charge.
    const appliedCoupon = input.couponCode
      ? await new CouponService(db).resolveOrThrow({
          code: input.couponCode,
          accountId: input.accountId,
          planCatalogId: catalogPlan.id,
          planPrice: catalogPlan.price,
        })
      : null;
    const amountPaise = appliedCoupon?.breakdown.payablePaise ?? listPricePaise;

    const pendingSubscription = await repo.createSubscription({
      accountId: input.accountId,
      plan: catalogPlan.plan,
      planCatalogId: catalogPlan.id,
      status: 'pending',
    });
    if (!pendingSubscription) {
      throw new AppError(
        'SUBSCRIPTION_CREATE_FAILED',
        'Failed to create subscription',
        500,
      );
    }

    const receipt = `bb_${pendingSubscription.id.replace(/-/g, '').slice(0, 24)}`;
    const order = await this.razorpay.createOrder({
      amountPaise,
      currency: 'INR',
      receipt,
      notes: {
        account_id: input.accountId,
        subscription_id: pendingSubscription.id,
        plan_id: catalogPlan.id,
        plan: catalogPlan.plan,
        ...(appliedCoupon ? { coupon: appliedCoupon.coupon.code } : {}),
      },
    });

    const payment = await repo.createPayment({
      accountId: input.accountId,
      subscriptionId: pendingSubscription.id,
      plan: catalogPlan.plan,
      planCatalogId: catalogPlan.id,
      amount: paiseToRupeesString(amountPaise),
      currency: 'INR',
      razorpayOrderId: order.id,
      coupon: appliedCoupon
        ? {
            couponId: appliedCoupon.coupon.id,
            couponCode: appliedCoupon.coupon.code,
            originalAmount: paiseToRupeesString(listPricePaise),
            discountAmount: paiseToRupeesString(
              appliedCoupon.breakdown.discountPaise,
            ),
          }
        : undefined,
    });
    if (!payment) {
      throw new AppError(
        'PAYMENT_CREATE_FAILED',
        'Failed to create payment',
        500,
      );
    }

    logger?.info(
      {
        accountId: input.accountId,
        planId: catalogPlan.id,
        orderId: order.id,
        paymentId: payment.id,
      },
      'Order Created',
    );

    return {
      paymentUuid: payment.id,
      razorpayOrderId: order.id,
      razorpayKey: this.razorpay.getKeyId(),
      amount: amountPaise,
      currency: order.currency,
      businessName: ownerName,
      ownerName,
      businessEmail,
      businessPhone,
      originalAmount: paiseToRupeesString(listPricePaise),
      discountAmount: paiseToRupeesString(
        appliedCoupon?.breakdown.discountPaise ?? 0,
      ),
      couponCode: appliedCoupon?.coupon.code ?? null,
    };
  }

  /** Price preview for the checkout screen; same rules as `createOrder`. */
  async previewCoupon(input: {
    accountId: string;
    planId: string;
    code: string;
  }): Promise<CouponPreview> {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    const plan = await new SubscriptionRepository(db).getPlanById(input.planId);
    if (
      !plan?.isActive ||
      !PURCHASABLE_PLANS.includes(
        plan.plan as (typeof PURCHASABLE_PLANS)[number],
      )
    ) {
      throw new AppError(
        'INVALID_PLAN',
        'Plan is not available for purchase',
        400,
      );
    }
    return new CouponService(db).preview({
      code: input.code,
      accountId: input.accountId,
      planCatalogId: plan.id,
      planPrice: plan.price,
    });
  }

  /**
   * Hosted Razorpay payment link for buying a plan outside the app (WhatsApp).
   * Same rules as createOrder: no double charge while Apple manages the plan,
   * only purchasable plans, email and phone required. Activation happens in the
   * webhook (payment_link.paid / payment.captured), exactly like orders.
   */
  async createPaymentLink(
    input: { accountId: string; planId: string; couponCode?: string },
    logger?: FastifyBaseLogger,
  ): Promise<{ url: string; paymentId: string }> {
    const db = getDb();
    if (!db) {
      throw new AppError('DATABASE_NOT_CONFIGURED', 'Database is not configured', 503);
    }
    const repo = new SubscriptionRepository(db);

    const active = await repo.getActiveSubscriptionForAccount(input.accountId);
    if (active?.provider === 'apple' && active.expiresAt && active.expiresAt > new Date()) {
      throw new AppError(
        'PROVIDER_CONFLICT',
        'Your plan is managed by Apple. Renew it from your iPhone or iPad (Settings > Subscriptions).',
        409,
      );
    }

    const account = await repo.getAccountById(input.accountId);
    if (!account) throw new AppError('NOT_FOUND', 'Account not found', 404);
    const email = account.email?.trim() ?? '';
    const phone = account.phone?.trim() ?? '';
    if (!email || !phone) {
      throw new AppError('ACCOUNT_PROFILE_INCOMPLETE', 'Email and phone are required before purchasing.', 400);
    }

    const catalogPlan = await repo.getPlanById(input.planId);
    if (
      !catalogPlan?.isActive ||
      catalogPlan.durationDays <= 0 ||
      !PURCHASABLE_PLANS.includes(catalogPlan.plan as (typeof PURCHASABLE_PLANS)[number])
    ) {
      throw new AppError('INVALID_PLAN', 'Plan is not available for purchase', 400);
    }
    const listPricePaise = priceToPaise(catalogPlan.price);
    if (listPricePaise <= 0) throw new AppError('INVALID_PLAN', 'Plan price is invalid', 400);

    // Same coupon rules as in-app checkout; redeemed when the link is paid.
    const appliedCoupon = input.couponCode
      ? await new CouponService(db).resolveOrThrow({
          code: input.couponCode,
          accountId: input.accountId,
          planCatalogId: catalogPlan.id,
          planPrice: catalogPlan.price,
        })
      : null;
    const amountPaise = appliedCoupon?.breakdown.payablePaise ?? listPricePaise;

    const subscription = await repo.createSubscription({
      accountId: input.accountId,
      plan: catalogPlan.plan,
      planCatalogId: catalogPlan.id,
      status: 'pending',
    });
    if (!subscription) {
      throw new AppError('SUBSCRIPTION_CREATE_FAILED', 'Failed to create subscription', 500);
    }
    const payment = await repo.createPayment({
      accountId: input.accountId,
      subscriptionId: subscription.id,
      plan: catalogPlan.plan,
      planCatalogId: catalogPlan.id,
      amount: paiseToRupeesString(amountPaise),
      currency: 'INR',
      razorpayOrderId: null,
      coupon: appliedCoupon
        ? {
            couponId: appliedCoupon.coupon.id,
            couponCode: appliedCoupon.coupon.code,
            originalAmount: paiseToRupeesString(listPricePaise),
            discountAmount: paiseToRupeesString(appliedCoupon.breakdown.discountPaise),
          }
        : undefined,
    });
    if (!payment) throw new AppError('PAYMENT_CREATE_FAILED', 'Failed to create payment', 500);

    const link = await this.razorpay.createPaymentLink({
      amountPaise,
      currency: 'INR',
      description: `${catalogPlan.name} (${catalogPlan.durationDays} days)`,
      referenceId: payment.id,
      customer: {
        name: account.name?.trim() || 'Customer',
        email,
        contact: phone.startsWith('+') ? phone : `+${phone}`,
      },
      expiresAt: new Date(Date.now() + 24 * 60 * 60 * 1000),
      notes: {
        account_id: input.accountId,
        subscription_id: subscription.id,
        plan_id: catalogPlan.id,
        bb_payment_id: payment.id,
        source: 'whatsapp',
      },
    });
    // The link id is kept in the order-id column until the paid webhook arrives.
    await repo.setRazorpayOrderId(payment.id, link.id);

    logger?.info(
      { accountId: input.accountId, planId: catalogPlan.id, paymentId: payment.id },
      'Payment link created',
    );
    return { url: link.shortUrl, paymentId: payment.id };
  }

  async verifyPayment(
    input: VerifyPaymentInput,
    logger?: FastifyBaseLogger,
  ): Promise<VerifyPaymentResponse> {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }

    const repo = new SubscriptionRepository(db);
    const payment = await repo.getPaymentById(input.paymentUuid);
    if (!payment || payment.accountId !== input.accountId) {
      throw new AppError('PAYMENT_NOT_FOUND', 'Payment not found', 404);
    }

    if (payment.razorpayOrderId !== input.razorpayOrderId) {
      throw new AppError(
        'PAYMENT_MISMATCH',
        'Order id does not match payment record',
        400,
      );
    }

    if (payment.paymentStatus === 'paid') {
      const account = await repo.getAccountById(input.accountId);
      return {
        activated: true,
        plan: account?.currentPlan ?? payment.plan,
        expiresAt:
          account?.planExpiresAt?.toISOString() ?? new Date().toISOString(),
      };
    }

    if (payment.paymentStatus !== 'created') {
      throw new AppError(
        'PAYMENT_UNAVAILABLE',
        'Payment is no longer valid',
        410,
      );
    }

    if (
      !this.razorpay.verifyPaymentSignature(
        input.razorpayOrderId,
        input.razorpayPaymentId,
        input.razorpaySignature,
      )
    ) {
      logger?.warn(
        { paymentUuid: input.paymentUuid },
        'Payment verification failed: invalid signature',
      );
      throw new AppError('INVALID_SIGNATURE', 'Invalid payment signature', 401);
    }

    const paidAt = new Date();
    const activation = await db.transaction(async (tx) => {
      const txRepo = new SubscriptionRepository(tx as unknown as DbExecutor);
      return this.activatePaidPayment({
        repo: txRepo,
        payment,
        razorpayOrderId: input.razorpayOrderId,
        razorpayPaymentId: input.razorpayPaymentId,
        paidAt,
        logger,
      });
    });

    logger?.info(
      {
        accountId: input.accountId,
        paymentUuid: input.paymentUuid,
        plan: activation.plan,
      },
      'Payment Verified',
    );

    return {
      activated: true,
      plan: activation.plan,
      expiresAt: activation.expiresAt.toISOString(),
    };
  }

  private async activatePaidPayment(input: {
    repo: SubscriptionRepository;
    payment: NonNullable<
      Awaited<ReturnType<SubscriptionRepository['getPaymentById']>>
    >;
    razorpayOrderId: string;
    razorpayPaymentId: string;
    paidAt: Date;
    logger?: FastifyBaseLogger;
  }): Promise<{ plan: SubscriptionPlanCode; expiresAt: Date }> {
    const {
      repo,
      payment,
      razorpayOrderId,
      razorpayPaymentId,
      paidAt,
      logger,
    } = input;

    if (!payment.accountId) {
      throw new AppError('PAYMENT_INVALID', 'Payment missing account', 500);
    }

    await repo.markPaymentPaid({
      paymentId: payment.id,
      razorpayPaymentId,
      paidAt,
    });

    // Same transaction as the payment flip: a coupon is consumed only by a paid
    // checkout. The unique payment_id makes webhook/verify replays no-ops.
    if (payment.couponId) {
      await new CouponRepository(repo.db).recordRedemption({
        couponId: payment.couponId,
        accountId: payment.accountId,
        paymentId: payment.id,
        subscriptionId: payment.subscriptionId,
        originalAmount: payment.originalAmount ?? payment.amount,
        discountAmount: payment.discountAmount ?? '0',
        finalAmount: payment.amount,
      });
    }

    if (!payment.subscriptionId) {
      throw new AppError(
        'SUBSCRIPTION_NOT_FOUND',
        'Subscription not linked to payment',
        500,
      );
    }

    const subscription = await repo.getSubscriptionById(payment.subscriptionId);
    if (!subscription) {
      throw new AppError(
        'SUBSCRIPTION_NOT_FOUND',
        'Subscription not found',
        404,
      );
    }

    const catalogPlan = payment.planCatalogId
      ? await repo.getPlanById(payment.planCatalogId)
      : await repo.getPlanByCode(subscription.plan);
    if (!catalogPlan) {
      throw new AppError('INVALID_PLAN', 'Plan catalog entry missing', 500);
    }

    const account = await repo.getAccountById(payment.accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    const oldPlan = account.currentPlan;
    const newPlan = subscription.plan;
    const startsAt = paidAt;

    // Referral days earned while there was no self-managed licence to extend.
    const referralBonusDays = await ReferralService.consumeBanked(
      repo.db,
      payment.accountId,
    );

    // Advance renewal: a purchase made while a licence is still active is
    // added after its current expiry, never replacing the remaining days.
    const { expiresAt, carriedOverFrom } = computePaidTermExpiry({
      paidAt,
      durationDays: catalogPlan.durationDays,
      bonusDays: referralBonusDays,
      current: {
        plan: account.currentPlan,
        status: account.planStatus,
        expiresAt: account.planExpiresAt,
      },
    });

    await repo.expireActiveSubscriptionsForAccount(
      payment.accountId,
      subscription.id,
    );

    await repo.activateSubscription({
      subscriptionId: subscription.id,
      startsAt,
      expiresAt,
    });

    await repo.updateAccountPlan({
      accountId: payment.accountId,
      currentPlan: newPlan,
      planStatus: 'active',
      planExpiresAt: expiresAt,
    });

    await repo.syncOwnedBusinessPlansFromAccount({
      accountId: payment.accountId,
      currentPlan: newPlan,
      planStatus: 'active',
      planExpiresAt: expiresAt,
    });

    const eventName = resolvePurchaseEvent(oldPlan, newPlan);
    await repo.insertHistory({
      accountId: payment.accountId,
      oldPlan,
      newPlan,
      event: eventName,
      metadata: {
        orderId: razorpayOrderId,
        paymentId: razorpayPaymentId,
        subscriptionId: subscription.id,
        planCatalogId: catalogPlan.id,
        ...(referralBonusDays > 0 ? { referralBonusDays } : {}),
        ...(carriedOverFrom
          ? {
              advanceRenewal: true,
              previousExpiresAt: carriedOverFrom.toISOString(),
            }
          : {}),
        ...(payment.couponCode
          ? {
              couponCode: payment.couponCode,
              discountAmount: payment.discountAmount,
            }
          : {}),
      },
    });

    // If this is a referred customer's first paid purchase, reward whoever referred them.
    await ReferralService.onPaidPurchase(repo.db, payment.accountId, payment.id);

    logger?.info(
      {
        accountId: payment.accountId,
        oldPlan,
        newPlan,
        event: eventName,
      },
      'Plan Activated',
    );

    return { plan: newPlan, expiresAt };
  }

  async handleWebhook(
    rawBody: string | Buffer,
    signature: string | undefined,
    payload: WebhookPayload,
    logger?: FastifyBaseLogger,
  ): Promise<{ handled: boolean }> {
    if (!signature) {
      logger?.warn('Verification Failure: missing webhook signature');
      throw new AppError('INVALID_SIGNATURE', 'Missing webhook signature', 401);
    }

    if (!this.razorpay.verifyWebhookSignature(rawBody, signature)) {
      logger?.warn('Verification Failure: invalid webhook signature');
      throw new AppError('INVALID_SIGNATURE', 'Invalid webhook signature', 401);
    }

    logger?.info({ event: payload.event }, 'Webhook Verified');

    const event = payload.event;
    const isPaymentLinkPaid = event === 'payment_link.paid';
    if (
      event !== RAZORPAY_WEBHOOK_EVENTS.PAYMENT_CAPTURED &&
      event !== RAZORPAY_WEBHOOK_EVENTS.ORDER_PAID &&
      !isPaymentLinkPaid
    ) {
      return { handled: false };
    }

    const linkEntity = payload.payload?.payment_link?.entity;
    const paymentNotes = payload.payload?.payment?.entity?.notes;
    const bbPaymentId =
      linkEntity?.reference_id ??
      (paymentNotes && !Array.isArray(paymentNotes)
        ? paymentNotes.bb_payment_id
        : undefined);

    const orderId =
      payload.payload?.payment?.entity?.order_id ??
      payload.payload?.order?.entity?.id ??
      linkEntity?.order_id ??
      linkEntity?.id;
    const paymentId = payload.payload?.payment?.entity?.id ?? undefined;

    if (!orderId && !bbPaymentId) {
      throw new AppError(
        'WEBHOOK_INVALID',
        'Webhook payload missing order id',
        400,
      );
    }

    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }

    const lookupRepo = new SubscriptionRepository(db);
    // Payments made through a WhatsApp payment link are found by our own
    // payment id (echoed back by Razorpay); order payments by Razorpay order id.
    const existingPayment =
      (bbPaymentId ? await lookupRepo.getPaymentById(bbPaymentId) : null) ??
      (orderId ? await lookupRepo.getPaymentByRazorpayOrderId(orderId) : null);

    if (!existingPayment) {
      throw new AppError(
        'PAYMENT_NOT_FOUND',
        'Payment not found for order',
        404,
      );
    }

    if (existingPayment.paymentStatus === 'paid') {
      logger?.info({ orderId: orderId ?? bbPaymentId }, 'Duplicate webhook ignored');
      return { handled: true };
    }

    logger?.info(
      { orderId: orderId ?? bbPaymentId, razorpayPaymentId: paymentId },
      'Payment Received',
    );

    await db.transaction(async (tx) => {
      const repo = new SubscriptionRepository(tx as unknown as DbExecutor);
      await this.activatePaidPayment({
        repo,
        payment: existingPayment,
        razorpayOrderId: orderId ?? bbPaymentId ?? 'unknown',
        razorpayPaymentId: paymentId ?? `unknown_${orderId ?? bbPaymentId}`,
        paidAt: new Date(),
        logger,
      });
    });

    return { handled: true };
  }

  async expireDueSubscriptions(logger?: FastifyBaseLogger): Promise<number> {
    const db = getDb();
    if (!db) {
      return 0;
    }

    const repo = new SubscriptionRepository(db);
    const now = new Date();
    const expiredRows = await repo.findExpiredActiveSubscriptions(now);
    let count = 0;

    for (const subscription of expiredRows) {
      const accountId = subscription.accountId;
      if (!accountId) {
        continue;
      }

      await db.transaction(async (tx) => {
        const txRepo = new SubscriptionRepository(tx as unknown as DbExecutor);
        const updated = await txRepo.expireSubscription(subscription.id);
        if (!updated) {
          return;
        }

        await txRepo.updateAccountPlan({
          accountId,
          currentPlan: 'no_plan',
          planStatus: 'active',
          planExpiresAt: null,
        });

        await txRepo.syncOwnedBusinessPlansFromAccount({
          accountId,
          currentPlan: 'no_plan',
          planStatus: 'active',
          planExpiresAt: null,
        });

        await txRepo.insertHistory({
          accountId,
          oldPlan: subscription.plan,
          newPlan: 'no_plan',
          event: SUBSCRIPTION_HISTORY_EVENTS.EXPIRED,
          metadata: { subscriptionId: subscription.id },
        });

        await txRepo.insertHistory({
          accountId,
          oldPlan: subscription.plan,
          newPlan: 'no_plan',
          event: SUBSCRIPTION_HISTORY_EVENTS.DOWNGRADED,
          metadata: { subscriptionId: subscription.id },
        });

        count += 1;
        logger?.info(
          {
            accountId,
            subscriptionId: subscription.id,
            plan: subscription.plan,
          },
          'Plan Expired',
        );
      });
    }

    return count;
  }

  async cancelSubscription(
    accountId: string,
    userRole?: UserRole,
  ): Promise<{ expiresAt: string | null; status: 'cancelled' }> {
    await AccountEntitlementService.fromGlobalDb().assertOwnerRole(
      userRole,
      'Only the account owner can cancel the subscription',
    );

    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }

    const repo = new SubscriptionRepository(db);

    // Apple subscriptions can only be cancelled with Apple; revoking access here
    // would leave the user paying for a plan the app no longer honours.
    const current = await repo.getActiveSubscriptionForAccount(accountId);
    if (current?.provider === 'apple') {
      throw new AppError(
        'PROVIDER_CONFLICT',
        'This plan is managed by Apple. Cancel it in Settings > Subscriptions on your iPhone or iPad.',
        409,
      );
    }

    const account = await repo.getAccountById(accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    if (account.currentPlan === 'no_plan') {
      throw new AppError(
        'NO_ACTIVE_SUBSCRIPTION',
        'There is no active subscription to cancel',
        400,
      );
    }

    const licensed = isLicensedPlan(
      account.currentPlan,
      account.planExpiresAt,
      account.planStatus,
    );
    if (!licensed) {
      throw new AppError(
        'NO_ACTIVE_SUBSCRIPTION',
        'There is no active subscription to cancel',
        400,
      );
    }

    const oldPlan = account.currentPlan;

    await db.transaction(async (tx) => {
      const txRepo = new SubscriptionRepository(tx as unknown as DbExecutor);
      await txRepo.cancelActiveSubscriptionsForAccount(accountId);

      await txRepo.updateAccountPlan({
        accountId,
        currentPlan: 'no_plan',
        planStatus: 'active',
        planExpiresAt: null,
      });

      await txRepo.syncOwnedBusinessPlansFromAccount({
        accountId,
        currentPlan: 'no_plan',
        planStatus: 'active',
        planExpiresAt: null,
      });

      await txRepo.insertHistory({
        accountId,
        oldPlan,
        newPlan: 'no_plan',
        event: SUBSCRIPTION_HISTORY_EVENTS.CANCELLED,
        metadata: { noRefund: true, immediateRevocation: true },
      });
    });

    return {
      expiresAt: null,
      status: 'cancelled',
    };
  }
}
