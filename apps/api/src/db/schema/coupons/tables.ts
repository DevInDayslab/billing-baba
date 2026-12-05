import { sql } from 'drizzle-orm';
import {
  boolean,
  check,
  index,
  integer,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { money, timestamptz, uuidPrimaryKey } from '../columns';
import { accounts } from '../identity/tables';
import { subscriptionPayments, subscriptions } from '../subscription/tables';

export const coupons = pgTable(
  'coupons',
  {
    id: uuidPrimaryKey(),
    /** Stored upper-cased; lookups are case-insensitive. */
    code: text('code').notNull(),
    description: text('description'),
    /** Phase 2 supports `percent` only (docs/phase-2-scope.md 3.1). */
    discountType: text('discount_type').notNull().default('percent'),
    /** Percent off the plan price, e.g. 20.00 for 20%. */
    discountValue: money('discount_value').notNull(),
    /** Optional rupee ceiling on the discount. */
    maxDiscountAmount: money('max_discount_amount'),
    isActive: boolean('is_active').notNull().default(true),
    validFrom: timestamptz('valid_from'),
    validTo: timestamptz('valid_to'),
    /** Total paid redemptions allowed; null = unlimited. */
    usageLimit: integer('usage_limit'),
    /** Paid redemptions allowed per account; null = unlimited. */
    perAccountLimit: integer('per_account_limit').default(1),
    /** subscription_plans ids this coupon applies to; empty = every plan. */
    applicablePlanIds: uuid('applicable_plan_ids')
      .array()
      .notNull()
      .default(sql`'{}'::uuid[]`),
    createdByAdminId: uuid('created_by_admin_id'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_coupons_code_upper').on(sql`upper(${table.code})`),
    check(
      'ck_coupons_percent_range',
      sql`${table.discountValue} > 0 AND ${table.discountValue} < 100`,
    ),
  ],
);

/** One row per paid checkout that used a coupon; `payment_id` is unique, so webhook replays cannot double count. */
export const couponRedemptions = pgTable(
  'coupon_redemptions',
  {
    id: uuidPrimaryKey(),
    couponId: uuid('coupon_id')
      .notNull()
      .references(() => coupons.id),
    /** Nulled (not deleted) when the account is purged, so coupon stats survive. */
    accountId: uuid('account_id').references(() => accounts.id),
    paymentId: uuid('payment_id')
      .notNull()
      .references(() => subscriptionPayments.id),
    subscriptionId: uuid('subscription_id').references(() => subscriptions.id),
    originalAmount: money('original_amount').notNull(),
    discountAmount: money('discount_amount').notNull(),
    finalAmount: money('final_amount').notNull(),
    redeemedAt: timestamptz('redeemed_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_coupon_redemptions_payment').on(table.paymentId),
    index('idx_coupon_redemptions_coupon').on(table.couponId),
    index('idx_coupon_redemptions_account_coupon').on(
      table.accountId,
      table.couponId,
    ),
  ],
);
