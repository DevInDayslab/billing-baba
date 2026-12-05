import { and, asc, desc, eq, isNotNull, lt, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import {
  accounts,
  businesses,
  subscriptionHistory,
  subscriptionPayments,
  subscriptionPlans,
  subscriptions,
  users,
} from '../../db/schema';
import type {
  SubscriptionPlanCode,
  SubscriptionStatusCode,
} from './subscription.types';

export type DbExecutor = Database;

export class SubscriptionRepository {
  constructor(readonly db: DbExecutor) {}

  async getPurchasablePlans() {
    return this.db
      .select()
      .from(subscriptionPlans)
      .where(
        and(
          eq(subscriptionPlans.isActive, true),
          eq(subscriptionPlans.plan, 'pro'),
        ),
      )
      .orderBy(subscriptionPlans.durationDays);
  }

  async getActivePlans() {
    return this.getPurchasablePlans();
  }

  async getPlanById(planId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptionPlans)
      .where(eq(subscriptionPlans.id, planId))
      .limit(1);
    return row ?? null;
  }

  async getPlanByCode(plan: SubscriptionPlanCode) {
    const [row] = await this.db
      .select()
      .from(subscriptionPlans)
      .where(eq(subscriptionPlans.plan, plan))
      .limit(1);
    return row ?? null;
  }

  async getAccountById(accountId: string) {
    const [row] = await this.db
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    return row ?? null;
  }

  async getBusinessById(businessId: string) {
    const [row] = await this.db
      .select()
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    return row ?? null;
  }

  async getBusinessOwnerAccountId(businessId: string) {
    const [owner] = await this.db
      .select({ accountId: users.accountId })
      .from(users)
      .where(
        and(
          eq(users.businessId, businessId),
          eq(users.role, 'owner'),
          eq(users.isDeleted, false),
        ),
      )
      .limit(1);
    return owner?.accountId ?? null;
  }

  async countOwnedBusinessesForAccount(accountId: string): Promise<number> {
    const [row] = await this.db
      .select({ count: sql<number>`count(distinct ${businesses.id})::int` })
      .from(businesses)
      .innerJoin(users, eq(users.businessId, businesses.id))
      .where(
        and(
          eq(users.accountId, accountId),
          eq(users.role, 'owner'),
          eq(users.isDeleted, false),
          eq(businesses.isDeleted, false),
        ),
      );
    return row?.count ?? 0;
  }

  async countGstCompaniesForOwner(accountId: string, excludeBusinessId?: string) {
    const conditions = [
      eq(users.accountId, accountId),
      eq(users.role, 'owner'),
      eq(users.isDeleted, false),
      eq(businesses.isDeleted, false),
      isNotNull(businesses.gstin),
      sql`trim(${businesses.gstin}) <> ''`,
    ];
    if (excludeBusinessId) {
      conditions.push(sql`${businesses.id} <> ${excludeBusinessId}`);
    }

    const [row] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(businesses)
      .innerJoin(users, eq(users.businessId, businesses.id))
      .where(and(...conditions));
    return row?.count ?? 0;
  }

  async getActiveSubscriptionForAccount(accountId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.status, 'active'),
        ),
      )
      .orderBy(desc(subscriptions.createdAt))
      .limit(1);
    return row ?? null;
  }

  async getActiveSubscription(businessId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.businessId, businessId),
          eq(subscriptions.status, 'active'),
        ),
      )
      .orderBy(desc(subscriptions.createdAt))
      .limit(1);
    return row ?? null;
  }

  async createSubscription(input: {
    accountId: string;
    businessId?: string | null;
    plan: SubscriptionPlanCode;
    planCatalogId: string;
    status: SubscriptionStatusCode;
  }) {
    const [row] = await this.db
      .insert(subscriptions)
      .values({
        accountId: input.accountId,
        businessId: input.businessId ?? null,
        plan: input.plan,
        planCatalogId: input.planCatalogId,
        status: input.status,
      })
      .returning();
    return row;
  }

  async createPayment(input: {
    accountId: string;
    businessId?: string | null;
    subscriptionId: string;
    plan: SubscriptionPlanCode;
    planCatalogId: string;
    amount: string;
    currency: string;
    /** Null for payment-link payments until the link exists. */
    razorpayOrderId?: string | null;
    coupon?: {
      couponId: string;
      couponCode: string;
      originalAmount: string;
      discountAmount: string;
    };
  }) {
    const [row] = await this.db
      .insert(subscriptionPayments)
      .values({
        accountId: input.accountId,
        businessId: input.businessId ?? null,
        subscriptionId: input.subscriptionId,
        plan: input.plan,
        planCatalogId: input.planCatalogId,
        amount: input.amount,
        currency: input.currency,
        razorpayOrderId: input.razorpayOrderId ?? null,
        paymentStatus: 'created',
        couponId: input.coupon?.couponId ?? null,
        couponCode: input.coupon?.couponCode ?? null,
        originalAmount: input.coupon?.originalAmount ?? null,
        discountAmount: input.coupon?.discountAmount ?? null,
      })
      .returning();
    return row;
  }

  async getPaymentById(paymentId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptionPayments)
      .where(eq(subscriptionPayments.id, paymentId))
      .limit(1);
    return row ?? null;
  }

  /** Payment-link payments store the link id (plink_…) here until paid. */
  async setRazorpayOrderId(paymentId: string, razorpayOrderId: string) {
    await this.db
      .update(subscriptionPayments)
      .set({ razorpayOrderId })
      .where(eq(subscriptionPayments.id, paymentId));
  }

  async getPaymentByRazorpayOrderId(razorpayOrderId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptionPayments)
      .where(eq(subscriptionPayments.razorpayOrderId, razorpayOrderId))
      .limit(1);
    return row ?? null;
  }

  async getSubscriptionById(subscriptionId: string) {
    const [row] = await this.db
      .select()
      .from(subscriptions)
      .where(eq(subscriptions.id, subscriptionId))
      .limit(1);
    return row ?? null;
  }

  async markPaymentPaid(input: {
    paymentId: string;
    razorpayPaymentId: string;
    paidAt: Date;
  }) {
    const [row] = await this.db
      .update(subscriptionPayments)
      .set({
        paymentStatus: 'paid',
        razorpayPaymentId: input.razorpayPaymentId,
        paidAt: input.paidAt,
      })
      .where(eq(subscriptionPayments.id, input.paymentId))
      .returning();
    return row ?? null;
  }

  async activateSubscription(input: {
    subscriptionId: string;
    startsAt: Date;
    expiresAt: Date;
  }) {
    const [row] = await this.db
      .update(subscriptions)
      .set({
        status: 'active',
        startsAt: input.startsAt,
        expiresAt: input.expiresAt,
        updatedAt: new Date(),
      })
      .where(eq(subscriptions.id, input.subscriptionId))
      .returning();
    return row ?? null;
  }

  async setSubscriptionExpiry(subscriptionId: string, expiresAt: Date) {
    await this.db
      .update(subscriptions)
      .set({ expiresAt, updatedAt: new Date() })
      .where(eq(subscriptions.id, subscriptionId));
  }

  async expireSubscription(subscriptionId: string) {
    const [row] = await this.db
      .update(subscriptions)
      .set({
        status: 'expired',
        updatedAt: new Date(),
      })
      .where(
        and(
          eq(subscriptions.id, subscriptionId),
          eq(subscriptions.status, 'active'),
        ),
      )
      .returning();
    return row ?? null;
  }

  async cancelSubscription(subscriptionId: string) {
    const [row] = await this.db
      .update(subscriptions)
      .set({
        status: 'cancelled',
        updatedAt: new Date(),
      })
      .where(
        and(
          eq(subscriptions.id, subscriptionId),
          eq(subscriptions.status, 'active'),
        ),
      )
      .returning();
    return row ?? null;
  }

  async cancelActiveSubscriptionsForAccount(accountId: string) {
    const rows = await this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.status, 'active'),
        ),
      );

    const cancelled: typeof rows = [];
    for (const row of rows) {
      const updated = await this.cancelSubscription(row.id);
      if (updated) {
        cancelled.push(updated);
      }
    }
    return cancelled;
  }

  async expireActiveSubscriptionsForAccount(
    accountId: string,
    excludeSubscriptionId?: string,
  ) {
    const rows = await this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.accountId, accountId),
          eq(subscriptions.status, 'active'),
        ),
      );

    const expired: typeof rows = [];
    for (const row of rows) {
      if (excludeSubscriptionId && row.id === excludeSubscriptionId) {
        continue;
      }
      const updated = await this.expireSubscription(row.id);
      if (updated) {
        expired.push(updated);
      }
    }
    return expired;
  }

  async expireActiveSubscriptionsForBusiness(
    businessId: string,
    excludeSubscriptionId?: string,
  ) {
    const rows = await this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.businessId, businessId),
          eq(subscriptions.status, 'active'),
        ),
      );

    const expired: typeof rows = [];
    for (const row of rows) {
      if (excludeSubscriptionId && row.id === excludeSubscriptionId) {
        continue;
      }
      const updated = await this.expireSubscription(row.id);
      if (updated) {
        expired.push(updated);
      }
    }
    return expired;
  }

  async updateAccountPlan(input: {
    accountId: string;
    currentPlan: SubscriptionPlanCode;
    planStatus: SubscriptionStatusCode;
    planExpiresAt: Date | null;
  }) {
    const [row] = await this.db
      .update(accounts)
      .set({
        currentPlan: input.currentPlan,
        planStatus: input.planStatus,
        planExpiresAt: input.planExpiresAt,
        updatedAt: new Date(),
      })
      .where(eq(accounts.id, input.accountId))
      .returning();
    return row ?? null;
  }

  async syncOwnedBusinessPlansFromAccount(input: {
    accountId: string;
    currentPlan: SubscriptionPlanCode;
    planStatus: SubscriptionStatusCode;
    planExpiresAt: Date | null;
  }) {
    const ownedBusinesses = await this.db
      .select({ businessId: users.businessId })
      .from(users)
      .where(
        and(
          eq(users.accountId, input.accountId),
          eq(users.role, 'owner'),
          eq(users.isDeleted, false),
        ),
      );

    for (const row of ownedBusinesses) {
      await this.updateBusinessPlan({
        businessId: row.businessId,
        currentPlan: input.currentPlan,
        planStatus: input.planStatus,
        planExpiresAt: input.planExpiresAt,
      });
    }
  }

  async updateBusinessPlan(input: {
    businessId: string;
    currentPlan: SubscriptionPlanCode;
    planStatus: SubscriptionStatusCode;
    planExpiresAt: Date | null;
  }) {
    const [row] = await this.db
      .update(businesses)
      .set({
        currentPlan: input.currentPlan,
        planStatus: input.planStatus,
        planExpiresAt: input.planExpiresAt,
        updatedAt: new Date(),
      })
      .where(eq(businesses.id, input.businessId))
      .returning();
    return row ?? null;
  }

  async insertHistory(input: {
    accountId: string;
    businessId?: string | null;
    oldPlan: SubscriptionPlanCode;
    newPlan: SubscriptionPlanCode;
    event: string;
    metadata?: Record<string, unknown>;
  }) {
    const [row] = await this.db
      .insert(subscriptionHistory)
      .values({
        accountId: input.accountId,
        businessId: input.businessId ?? null,
        oldPlan: input.oldPlan,
        newPlan: input.newPlan,
        event: input.event,
        metadata: input.metadata ?? null,
      })
      .returning();
    return row;
  }

  async getHistoryForAccount(accountId: string) {
    return this.db
      .select()
      .from(subscriptionHistory)
      .where(eq(subscriptionHistory.accountId, accountId))
      .orderBy(asc(subscriptionHistory.createdAt));
  }

  async getHistory(businessId: string) {
    return this.db
      .select()
      .from(subscriptionHistory)
      .where(eq(subscriptionHistory.businessId, businessId))
      .orderBy(asc(subscriptionHistory.createdAt));
  }

  async findExpiredActiveSubscriptions(now: Date) {
    return this.db
      .select()
      .from(subscriptions)
      .where(
        and(
          eq(subscriptions.status, 'active'),
          lt(subscriptions.expiresAt, now),
        ),
      );
  }

  async listOwnedBusinessIds(accountId: string) {
    const rows = await this.db
      .select({ businessId: users.businessId })
      .from(users)
      .where(
        and(
          eq(users.accountId, accountId),
          eq(users.role, 'owner'),
          eq(users.isDeleted, false),
        ),
      );
    return rows.map((row) => row.businessId);
  }
}
