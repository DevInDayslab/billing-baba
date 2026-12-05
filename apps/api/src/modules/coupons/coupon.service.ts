import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { CouponRepository, type CouponRow } from './coupon.repository';
import {
  type CouponEvaluation,
  type CouponPriceBreakdown,
  type CouponRejectReason,
  type CouponRuleInput,
  evaluateCoupon,
  normalizeCouponCode,
  paiseToRupeesString,
  rupeesToPaise,
} from './coupon.rules';

export type CouponPreview =
  | {
      valid: true;
      code: string;
      discountPercent: number;
      /** Amounts in rupees (2dp string) and paise (what Razorpay is charged). */
      originalAmount: string;
      discountAmount: string;
      payableAmount: string;
      payablePaise: number;
    }
  | { valid: false; reason: CouponRejectReason; message: string };

export type AppliedCoupon = {
  coupon: CouponRow;
  breakdown: CouponPriceBreakdown;
};

export function couponRowToRule(row: CouponRow): CouponRuleInput {
  return {
    id: row.id,
    code: row.code,
    discountPercent: Number(row.discountValue),
    maxDiscountRupees:
      row.maxDiscountAmount === null ? null : Number(row.maxDiscountAmount),
    isActive: row.isActive,
    validFrom: row.validFrom,
    validTo: row.validTo,
    usageLimit: row.usageLimit,
    perAccountLimit: row.perAccountLimit,
    applicablePlanIds: row.applicablePlanIds,
  };
}

/**
 * Customer-facing coupon logic. The same `resolve` is used by the preview
 * endpoint and by checkout, so the previewed amount is the charged amount.
 */
export class CouponService {
  private readonly repo: CouponRepository;

  constructor(
    db: Database,
    private readonly now: () => Date = () => new Date(),
  ) {
    this.repo = new CouponRepository(db);
  }

  async resolve(input: {
    code: string;
    accountId: string;
    planCatalogId: string;
    planPrice: string;
  }): Promise<
    | { ok: true; applied: AppliedCoupon }
    | Extract<CouponEvaluation, { ok: false }>
  > {
    const normalized = normalizeCouponCode(input.code);
    const coupon = normalized ? await this.repo.findByCode(normalized) : null;
    if (!coupon) {
      return {
        ok: false,
        reason: 'NOT_FOUND',
        message: 'This coupon code is not valid.',
      };
    }

    const [totalRedemptions, accountRedemptions] = await Promise.all([
      this.repo.countRedemptions(coupon.id),
      this.repo.countRedemptions(coupon.id, input.accountId),
    ]);

    const evaluation = evaluateCoupon(couponRowToRule(coupon), {
      now: this.now(),
      planCatalogId: input.planCatalogId,
      planPricePaise: rupeesToPaise(input.planPrice),
      totalRedemptions,
      accountRedemptions,
    });
    if (!evaluation.ok) return evaluation;
    return { ok: true, applied: { coupon, breakdown: evaluation.breakdown } };
  }

  async preview(input: {
    code: string;
    accountId: string;
    planCatalogId: string;
    planPrice: string;
  }): Promise<CouponPreview> {
    const result = await this.resolve(input);
    if (!result.ok) {
      return { valid: false, reason: result.reason, message: result.message };
    }
    const { coupon, breakdown } = result.applied;
    return {
      valid: true,
      code: coupon.code,
      discountPercent: Number(coupon.discountValue),
      originalAmount: paiseToRupeesString(breakdown.originalPaise),
      discountAmount: paiseToRupeesString(breakdown.discountPaise),
      payableAmount: paiseToRupeesString(breakdown.payablePaise),
      payablePaise: breakdown.payablePaise,
    };
  }

  /** Checkout variant: throws a 400 with the reason instead of returning it. */
  async resolveOrThrow(input: {
    code: string;
    accountId: string;
    planCatalogId: string;
    planPrice: string;
  }): Promise<AppliedCoupon> {
    const result = await this.resolve(input);
    if (!result.ok) {
      throw new AppError(`COUPON_${result.reason}`, result.message, 400);
    }
    return result.applied;
  }
}
