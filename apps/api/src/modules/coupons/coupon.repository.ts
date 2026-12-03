import { and, desc, eq, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import {
  accounts,
  couponRedemptions,
  coupons,
  subscriptionPayments,
} from '../../db/schema';

export type CouponRow = typeof coupons.$inferSelect;

export class CouponRepository {
  constructor(private readonly db: Database) {}

  async findByCode(code: string): Promise<CouponRow | null> {
    const [row] = await this.db
      .select()
      .from(coupons)
      .where(sql`upper(${coupons.code}) = upper(${code})`)
      .limit(1);
    return row ?? null;
  }

  async findById(id: string): Promise<CouponRow | null> {
    const [row] = await this.db
      .select()
      .from(coupons)
      .where(eq(coupons.id, id))
      .limit(1);
    return row ?? null;
  }

  async countRedemptions(couponId: string, accountId?: string) {
    const [row] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(couponRedemptions)
      .where(
        accountId
          ? and(
              eq(couponRedemptions.couponId, couponId),
              eq(couponRedemptions.accountId, accountId),
            )
          : eq(couponRedemptions.couponId, couponId),
      );
    return row?.count ?? 0;
  }

  /**
   * Idempotent on `payment_id`: a webhook replay or a verify/webhook race
   * inserts at most one row.
   */
  async recordRedemption(input: {
    couponId: string;
    accountId: string | null;
    paymentId: string;
    subscriptionId: string | null;
    originalAmount: string;
    discountAmount: string;
    finalAmount: string;
  }): Promise<boolean> {
    const inserted = await this.db
      .insert(couponRedemptions)
      .values(input)
      .onConflictDoNothing({ target: couponRedemptions.paymentId })
      .returning({ id: couponRedemptions.id });
    return inserted.length > 0;
  }

  /** Per-coupon funnel: checkouts started, paid, discount given, revenue. */
  async getUsageStats(couponId: string) {
    const [started] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(subscriptionPayments)
      .where(eq(subscriptionPayments.couponId, couponId));
    const [paid] = await this.db
      .select({
        count: sql<number>`count(*)::int`,
        discount: sql<string>`coalesce(sum(${couponRedemptions.discountAmount}), 0)::text`,
        revenue: sql<string>`coalesce(sum(${couponRedemptions.finalAmount}), 0)::text`,
      })
      .from(couponRedemptions)
      .where(eq(couponRedemptions.couponId, couponId));
    return {
      checkoutsStarted: started?.count ?? 0,
      checkoutsPaid: paid?.count ?? 0,
      discountGiven: paid?.discount ?? '0',
      revenue: paid?.revenue ?? '0',
    };
  }

  async listPurchases(couponId: string, limit = 50) {
    return this.db
      .select({
        redemptionId: couponRedemptions.id,
        accountId: couponRedemptions.accountId,
        accountName: accounts.name,
        accountPhone: accounts.phone,
        originalAmount: couponRedemptions.originalAmount,
        discountAmount: couponRedemptions.discountAmount,
        finalAmount: couponRedemptions.finalAmount,
        redeemedAt: couponRedemptions.redeemedAt,
      })
      .from(couponRedemptions)
      .leftJoin(accounts, eq(accounts.id, couponRedemptions.accountId))
      .where(eq(couponRedemptions.couponId, couponId))
      .orderBy(desc(couponRedemptions.redeemedAt))
      .limit(limit);
  }
}
