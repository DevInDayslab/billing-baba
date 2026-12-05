import { sql } from 'drizzle-orm';
import {
  boolean,
  index,
  integer,
  jsonb,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { businesses } from '../business/tables';
import { money, timestamptz, uuidPrimaryKey } from '../columns';
import {
  paymentStatusEnum,
  subscriptionPlanEnum,
  subscriptionStatusEnum,
} from '../enums';
import { accounts } from '../identity/tables';

export const subscriptionPlans = pgTable(
  'subscription_plans',
  {
    id: uuidPrimaryKey(),
    plan: subscriptionPlanEnum('plan').notNull(),
    name: text('name').notNull(),
    price: money('price').notNull().default('0'),
    durationDays: integer('duration_days').notNull().default(0),
    isActive: boolean('is_active').notNull().default(true),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_subscription_plans_plan_duration').on(
      table.plan,
      table.durationDays,
    ),
  ],
);

export const subscriptions = pgTable(
  'subscriptions',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').references(() => accounts.id),
    businessId: uuid('business_id').references(() => businesses.id),
    plan: subscriptionPlanEnum('plan').notNull(),
    planCatalogId: uuid('plan_catalog_id').references(
      () => subscriptionPlans.id,
    ),
    status: subscriptionStatusEnum('status').notNull().default('pending'),
    startsAt: timestamptz('starts_at'),
    expiresAt: timestamptz('expires_at'),
    /** Billing provider: 'razorpay' (one-time orders) or 'apple' (StoreKit). */
    provider: text('provider').notNull().default('razorpay'),
    /** Apple: originalTransactionId — the stable subscription identity. */
    providerSubscriptionId: text('provider_subscription_id'),
    providerProductId: text('provider_product_id'),
    /** Provider-specific detail, e.g. apple: active|grace|billing_retry|expired|revoked. */
    providerStatus: text('provider_status'),
    autoRenew: boolean('auto_renew').notNull().default(false),
    environment: text('environment'),
    lastVerifiedAt: timestamptz('last_verified_at'),
    cancelledAt: timestamptz('cancelled_at'),
    refundedAt: timestamptz('refunded_at'),
    graceExpiresAt: timestamptz('grace_expires_at'),
    /** Apple: the paid period's real expiresDate (expires_at may be the grace end). */
    periodExpiresAt: timestamptz('period_expires_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_subscriptions_provider_subscription')
      .on(table.provider, table.providerSubscriptionId)
      .where(sql`${table.providerSubscriptionId} IS NOT NULL`),
    index('idx_subscriptions_business_status').on(
      table.businessId,
      table.status,
    ),
    index('idx_subscriptions_account_status').on(table.accountId, table.status),
    index('idx_subscriptions_expires_at').on(table.expiresAt),
  ],
);

export const subscriptionPayments = pgTable(
  'subscription_payments',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').references(() => accounts.id),
    businessId: uuid('business_id').references(() => businesses.id),
    subscriptionId: uuid('subscription_id').references(() => subscriptions.id),
    plan: subscriptionPlanEnum('plan').notNull(),
    planCatalogId: uuid('plan_catalog_id').references(
      () => subscriptionPlans.id,
    ),
    amount: money('amount').notNull(),
    currency: text('currency').notNull().default('INR'),
    razorpayOrderId: text('razorpay_order_id'),
    provider: text('provider').notNull().default('razorpay'),
    /** Apple: transactionId (unique per charge; idempotency key). */
    providerTransactionId: text('provider_transaction_id'),
    productId: text('product_id'),
    environment: text('environment'),
    razorpayPaymentId: text('razorpay_payment_id'),
    paymentStatus: paymentStatusEnum('payment_status')
      .notNull()
      .default('created'),
    paidAt: timestamptz('paid_at'),
    /** Coupon applied at checkout (no FK: keeps this table free of a cycle with coupons). */
    couponId: uuid('coupon_id'),
    couponCode: text('coupon_code'),
    /** Catalogue price before the coupon; `amount` is what Razorpay charges. */
    originalAmount: money('original_amount'),
    discountAmount: money('discount_amount'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_subscription_payments_coupon').on(table.couponId),
    uniqueIndex('uq_subscription_payments_razorpay_order_id')
      .on(table.razorpayOrderId)
      .where(sql`${table.razorpayOrderId} IS NOT NULL`),
    uniqueIndex('uq_subscription_payments_provider_transaction')
      .on(table.provider, table.providerTransactionId)
      .where(sql`${table.providerTransactionId} IS NOT NULL`),
    uniqueIndex('uq_subscription_payments_razorpay_payment_id')
      .on(table.razorpayPaymentId)
      .where(sql`${table.razorpayPaymentId} IS NOT NULL`),
    index('idx_subscription_payments_business_id').on(table.businessId),
    index('idx_subscription_payments_account_id').on(table.accountId),
  ],
);

export const subscriptionHistory = pgTable(
  'subscription_history',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').references(() => accounts.id),
    businessId: uuid('business_id').references(() => businesses.id),
    oldPlan: subscriptionPlanEnum('old_plan').notNull(),
    newPlan: subscriptionPlanEnum('new_plan').notNull(),
    event: text('event').notNull(),
    metadata: jsonb('metadata').$type<Record<string, unknown>>(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_subscription_history_business_id').on(
      table.businessId,
      table.createdAt,
    ),
    index('idx_subscription_history_account_id').on(
      table.accountId,
      table.createdAt,
    ),
  ],
);

/**
 * Provider webhook/notification log. `(provider, event_id)` is unique so a
 * redelivered Apple notificationUUID never causes a second entitlement change.
 * Deliberately has no account FK (nothing personal; survives account deletion).
 */
export const subscriptionProviderEvents = pgTable(
  'subscription_provider_events',
  {
    id: uuidPrimaryKey(),
    provider: text('provider').notNull(),
    eventId: text('event_id').notNull(),
    eventType: text('event_type').notNull(),
    subtype: text('subtype'),
    originalTransactionId: text('original_transaction_id'),
    environment: text('environment'),
    payload: jsonb('payload').$type<Record<string, unknown>>(),
    outcome: text('outcome'),
    receivedAt: timestamptz('received_at').notNull().defaultNow(),
    processedAt: timestamptz('processed_at'),
  },
  (table) => [
    uniqueIndex('uq_subscription_provider_events_event').on(
      table.provider,
      table.eventId,
    ),
    index('idx_subscription_provider_events_original').on(
      table.originalTransactionId,
    ),
  ],
);
