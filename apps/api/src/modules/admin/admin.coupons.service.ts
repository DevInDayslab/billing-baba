import { and, desc, eq, ilike, inArray, or, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import {
  coupons,
  subscriptionPayments,
  subscriptionPlans,
} from '../../db/schema';
import { AppError } from '../../shared/errors/app-error';
import { CouponRepository } from '../coupons/coupon.repository';
import { normalizeCouponCode } from '../coupons/coupon.rules';
import { AdminRepository } from './admin.repository';
import type { AdminActor } from './admin.types';

export type CouponInput = {
  code: string;
  description?: string | null;
  discountPercent: number;
  maxDiscountAmount?: number | null;
  isActive?: boolean;
  validFrom?: Date | null;
  validTo?: Date | null;
  usageLimit?: number | null;
  perAccountLimit?: number | null;
  applicablePlanIds?: string[];
};

type CouponRow = typeof coupons.$inferSelect;

function status(row: CouponRow, now = new Date()) {
  if (!row.isActive) return 'inactive';
  if (row.validFrom && now < row.validFrom) return 'scheduled';
  if (row.validTo && now > row.validTo) return 'expired';
  return 'active';
}

function serialize(row: CouponRow) {
  return {
    id: row.id,
    code: row.code,
    description: row.description,
    discountPercent: Number(row.discountValue),
    maxDiscountAmount:
      row.maxDiscountAmount === null ? null : Number(row.maxDiscountAmount),
    isActive: row.isActive,
    status: status(row),
    validFrom: row.validFrom?.toISOString() ?? null,
    validTo: row.validTo?.toISOString() ?? null,
    usageLimit: row.usageLimit,
    perAccountLimit: row.perAccountLimit,
    applicablePlanIds: row.applicablePlanIds,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

function audit(row: CouponRow) {
  const s = serialize(row);
  const { createdAt: _c, updatedAt: _u, ...rest } = s;
  return rest as Record<string, unknown>;
}

export class AdminCouponService {
  private readonly repo: CouponRepository;

  constructor(private readonly db: Database) {
    this.repo = new CouponRepository(db);
  }

  private async assertPlanIds(db: Database, ids: string[]) {
    if (ids.length === 0) return;
    const found = await db
      .select({ id: subscriptionPlans.id })
      .from(subscriptionPlans)
      .where(inArray(subscriptionPlans.id, ids));
    if (found.length !== new Set(ids).size) {
      throw new AppError('VALIDATION_ERROR', 'Unknown plan selected.', 400);
    }
  }

  private assertWindow(from?: Date | null, to?: Date | null) {
    if (from && to && to <= from) {
      throw new AppError(
        'VALIDATION_ERROR',
        'Valid-to must be after valid-from.',
        400,
      );
    }
  }

  async list(q?: string) {
    const like = q ? `%${q.replace(/[%_]/g, '\\$&')}%` : null;
    const rows = await this.db
      .select()
      .from(coupons)
      .where(
        like
          ? or(ilike(coupons.code, like), ilike(coupons.description, like))
          : undefined,
      )
      .orderBy(desc(coupons.createdAt));
    const stats = await this.db.execute(sql`
      select c.id,
        (select count(*) from subscription_payments p where p.coupon_id = c.id) as started,
        (select count(*) from coupon_redemptions r where r.coupon_id = c.id) as paid,
        (select coalesce(sum(r.discount_amount), 0) from coupon_redemptions r where r.coupon_id = c.id) as discount,
        (select coalesce(sum(r.final_amount), 0) from coupon_redemptions r where r.coupon_id = c.id) as revenue
      from coupons c
    `);
    const byId = new Map(
      Array.from(stats as ArrayLike<Record<string, unknown>>).map((r) => [
        String(r.id),
        r,
      ]),
    );
    return rows.map((row) => {
      const s = byId.get(row.id);
      return {
        ...serialize(row),
        stats: {
          checkoutsStarted: Number(s?.started ?? 0),
          checkoutsPaid: Number(s?.paid ?? 0),
          discountGiven: Number(s?.discount ?? 0),
          revenue: Number(s?.revenue ?? 0),
        },
      };
    });
  }

  async get(id: string) {
    const row = await this.repo.findById(id);
    if (!row) throw new AppError('NOT_FOUND', 'Coupon not found', 404);
    const [stats, purchases] = await Promise.all([
      this.repo.getUsageStats(id),
      this.repo.listPurchases(id, 100),
    ]);
    return {
      ...serialize(row),
      stats: {
        checkoutsStarted: stats.checkoutsStarted,
        checkoutsPaid: stats.checkoutsPaid,
        discountGiven: Number(stats.discountGiven),
        revenue: Number(stats.revenue),
      },
      purchases: purchases.map((p) => ({
        id: p.redemptionId,
        accountId: p.accountId,
        accountName: p.accountName,
        accountPhone: p.accountPhone,
        originalAmount: Number(p.originalAmount),
        discountAmount: Number(p.discountAmount),
        finalAmount: Number(p.finalAmount),
        redeemedAt: p.redeemedAt.toISOString(),
      })),
    };
  }

  async create(actor: AdminActor, input: CouponInput) {
    const code = normalizeCouponCode(input.code);
    this.assertWindow(input.validFrom, input.validTo);
    return this.db.transaction(async (tx) => {
      const db = tx as unknown as Database;
      await this.assertPlanIds(db, input.applicablePlanIds ?? []);
      if (await new CouponRepository(db).findByCode(code)) {
        throw new AppError(
          'COUPON_EXISTS',
          'A coupon with this code already exists.',
          409,
        );
      }
      const [row] = await db
        .insert(coupons)
        .values({
          code,
          description: input.description?.trim() || null,
          discountType: 'percent',
          discountValue: String(input.discountPercent),
          maxDiscountAmount:
            input.maxDiscountAmount == null
              ? null
              : String(input.maxDiscountAmount),
          isActive: input.isActive ?? true,
          validFrom: input.validFrom ?? null,
          validTo: input.validTo ?? null,
          usageLimit: input.usageLimit ?? null,
          perAccountLimit:
            input.perAccountLimit === undefined ? 1 : input.perAccountLimit,
          applicablePlanIds: input.applicablePlanIds ?? [],
          createdByAdminId: actor.id,
        })
        .returning();
      if (!row)
        throw new AppError('CREATE_FAILED', 'Could not create coupon', 500);
      await new AdminRepository(db).insertAudit(actor, {
        action: 'coupon.create',
        resourceType: 'coupon',
        resourceId: row.id,
        summary: `Created coupon ${row.code} (${input.discountPercent}% off)`,
        after: audit(row),
      });
      return serialize(row);
    });
  }

  async update(actor: AdminActor, id: string, input: Partial<CouponInput>) {
    this.assertWindow(input.validFrom, input.validTo);
    return this.db.transaction(async (tx) => {
      const db = tx as unknown as Database;
      const repo = new CouponRepository(db);
      const before = await repo.findById(id);
      if (!before) throw new AppError('NOT_FOUND', 'Coupon not found', 404);

      if (input.code !== undefined) {
        const code = normalizeCouponCode(input.code);
        if (code !== before.code) {
          const redeemed = await repo.countRedemptions(id);
          const [started] = await db
            .select({ count: sql<number>`count(*)::int` })
            .from(subscriptionPayments)
            .where(eq(subscriptionPayments.couponId, id));
          if (redeemed > 0 || (started?.count ?? 0) > 0) {
            throw new AppError(
              'COUPON_CODE_LOCKED',
              'The code cannot change once customers have used it. Create a new coupon instead.',
              409,
            );
          }
          if (await repo.findByCode(code)) {
            throw new AppError(
              'COUPON_EXISTS',
              'That code is already taken.',
              409,
            );
          }
        }
      }
      const nextFrom =
        input.validFrom === undefined ? before.validFrom : input.validFrom;
      const nextTo =
        input.validTo === undefined ? before.validTo : input.validTo;
      this.assertWindow(nextFrom, nextTo);
      if (input.applicablePlanIds)
        await this.assertPlanIds(db, input.applicablePlanIds);

      const [row] = await db
        .update(coupons)
        .set({
          ...(input.code !== undefined
            ? { code: normalizeCouponCode(input.code) }
            : {}),
          ...(input.description !== undefined
            ? { description: input.description?.trim() || null }
            : {}),
          ...(input.discountPercent !== undefined
            ? { discountValue: String(input.discountPercent) }
            : {}),
          ...(input.maxDiscountAmount !== undefined
            ? {
                maxDiscountAmount:
                  input.maxDiscountAmount === null
                    ? null
                    : String(input.maxDiscountAmount),
              }
            : {}),
          ...(input.isActive !== undefined ? { isActive: input.isActive } : {}),
          ...(input.validFrom !== undefined
            ? { validFrom: input.validFrom }
            : {}),
          ...(input.validTo !== undefined ? { validTo: input.validTo } : {}),
          ...(input.usageLimit !== undefined
            ? { usageLimit: input.usageLimit }
            : {}),
          ...(input.perAccountLimit !== undefined
            ? { perAccountLimit: input.perAccountLimit }
            : {}),
          ...(input.applicablePlanIds !== undefined
            ? { applicablePlanIds: input.applicablePlanIds }
            : {}),
          updatedAt: new Date(),
        })
        .where(and(eq(coupons.id, id)))
        .returning();
      if (!row) throw new AppError('NOT_FOUND', 'Coupon not found', 404);

      const toggled =
        input.isActive !== undefined && input.isActive !== before.isActive;
      await new AdminRepository(db).insertAudit(actor, {
        action: toggled
          ? row.isActive
            ? 'coupon.activate'
            : 'coupon.deactivate'
          : 'coupon.update',
        resourceType: 'coupon',
        resourceId: id,
        summary: toggled
          ? `${row.isActive ? 'Activated' : 'Deactivated'} coupon ${row.code}`
          : `Updated coupon ${row.code}`,
        before: audit(before),
        after: audit(row),
      });
      return serialize(row);
    });
  }
}
