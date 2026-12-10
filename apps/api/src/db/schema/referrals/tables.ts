import { sql } from 'drizzle-orm';
import {
  boolean,
  index,
  integer,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { timestamptz, uuidPrimaryKey } from '../columns';
import { accounts } from '../identity/tables';

/** One shareable code per account, created on first request. */
export const referralCodes = pgTable(
  'referral_codes',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id')
      .notNull()
      .references(() => accounts.id),
    /** Upper-case, unambiguous characters, e.g. BB7K2M9X. */
    code: text('code').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_referral_codes_account').on(table.accountId),
    uniqueIndex('uq_referral_codes_code').on(table.code),
  ],
);

/**
 * One row per referred account. `referee_account_id` is unique: an account can
 * only ever be referred once, which is what makes "one reward per referee"
 * structural rather than a check.
 */
export const referrals = pgTable(
  'referrals',
  {
    id: uuidPrimaryKey(),
    referrerAccountId: uuid('referrer_account_id')
      .notNull()
      .references(() => accounts.id),
    refereeAccountId: uuid('referee_account_id')
      .notNull()
      .references(() => accounts.id),
    codeUsed: text('code_used').notNull(),
    /** signed_up -> purchased (first paid purchase happened). */
    status: text('status').notNull().default('signed_up'),
    /** Days the referrer earns for this referral (0 when capped). */
    rewardDays: integer('reward_days').notNull().default(0),
    /** none | applied | banked | capped. Banked days apply at the referrer's next purchase. */
    rewardState: text('reward_state').notNull().default('none'),
    /** Payment that triggered the reward; unique so a replay cannot reward twice. */
    rewardPaymentId: uuid('reward_payment_id'),
    signedUpAt: timestamptz('signed_up_at').notNull().defaultNow(),
    purchasedAt: timestamptz('purchased_at'),
    rewardedAt: timestamptz('rewarded_at'),
    appliedAt: timestamptz('applied_at'),
  },
  (table) => [
    uniqueIndex('uq_referrals_referee').on(table.refereeAccountId),
    uniqueIndex('uq_referrals_reward_payment')
      .on(table.rewardPaymentId)
      .where(sql`${table.rewardPaymentId} IS NOT NULL`),
    index('idx_referrals_referrer').on(
      table.referrerAccountId,
      table.signedUpAt,
    ),
  ],
);

/** Single-row configuration (id = 'default'). Editable from the admin panel later. */
export const referralSettings = pgTable('referral_settings', {
  id: text('id').primaryKey().default('default'),
  enabled: boolean('enabled').notNull().default(true),
  rewardDays: integer('reward_days').notNull().default(30),
  /** Reward days one referrer can earn per rolling 365 days; never above 60 (enforced in referral.rules). */
  maxTotalRewardDays: integer('max_total_reward_days').default(60),
  /** How long after signing up an account may still enter a referral code. */
  applyWindowDays: integer('apply_window_days').notNull().default(14),
  updatedAt: timestamptz('updated_at').notNull().defaultNow(),
});

/** Single-row settings (id = 'default') for automatic renewal reminders; edited in the admin panel. */
export const renewalReminderSettings = pgTable('renewal_reminder_settings', {
  id: text('id').primaryKey().default('default'),
  enabled: boolean('enabled').notNull().default(false),
  daysBefore: integer('days_before').array().notNull().default(sql`'{7,3,1}'`),
  sendFromHour: integer('send_from_hour').notNull().default(10),
  updatedAt: timestamptz('updated_at').notNull().defaultNow(),
});
