/**
 * Pure coupon rules: no I/O, so every validation path is unit-testable.
 * All money is handled in integer paise to avoid float drift.
 */

/** Razorpay rejects orders below ₹1; a coupon may never push a plan under it. */
export const MIN_PAYABLE_PAISE = 100;

export type CouponRejectReason =
  | 'NOT_FOUND'
  | 'INACTIVE'
  | 'NOT_STARTED'
  | 'EXPIRED'
  | 'USAGE_LIMIT_REACHED'
  | 'ACCOUNT_LIMIT_REACHED'
  | 'PLAN_NOT_APPLICABLE'
  | 'NO_DISCOUNT';

export const COUPON_REJECT_MESSAGES: Record<CouponRejectReason, string> = {
  NOT_FOUND: 'This coupon code is not valid.',
  INACTIVE: 'This coupon is no longer active.',
  NOT_STARTED: 'This coupon is not valid yet.',
  EXPIRED: 'This coupon has expired.',
  USAGE_LIMIT_REACHED: 'This coupon has been fully redeemed.',
  ACCOUNT_LIMIT_REACHED: 'You have already used this coupon.',
  PLAN_NOT_APPLICABLE: 'This coupon does not apply to the selected plan.',
  NO_DISCOUNT: 'This coupon gives no discount on the selected plan.',
};

export type CouponRuleInput = {
  id: string;
  code: string;
  /** Percent off, 0 < x < 100. */
  discountPercent: number;
  /** Rupee ceiling on the discount, if any. */
  maxDiscountRupees: number | null;
  isActive: boolean;
  validFrom: Date | null;
  validTo: Date | null;
  usageLimit: number | null;
  perAccountLimit: number | null;
  /** Empty means every plan. */
  applicablePlanIds: string[];
};

export type CouponEvaluationContext = {
  now: Date;
  planCatalogId: string;
  planPricePaise: number;
  /** Paid redemptions of this coupon across all accounts. */
  totalRedemptions: number;
  /** Paid redemptions of this coupon by the buying account. */
  accountRedemptions: number;
};

export type CouponPriceBreakdown = {
  originalPaise: number;
  discountPaise: number;
  payablePaise: number;
};

export type CouponEvaluation =
  | { ok: true; breakdown: CouponPriceBreakdown }
  | { ok: false; reason: CouponRejectReason; message: string };

/** Uppercase and trim; coupons are case-insensitive, whitespace is never meaningful. */
export function normalizeCouponCode(code: string): string {
  return code.replace(/\s+/g, '').toUpperCase();
}

export function rupeesToPaise(rupees: number | string): number {
  return Math.round(Number(rupees) * 100);
}

export function paiseToRupeesString(paise: number): string {
  return (paise / 100).toFixed(2);
}

export function computeCouponDiscount(input: {
  pricePaise: number;
  discountPercent: number;
  maxDiscountRupees: number | null;
}): CouponPriceBreakdown {
  const { pricePaise, discountPercent, maxDiscountRupees } = input;
  let discountPaise = Math.round((pricePaise * discountPercent) / 100);
  if (maxDiscountRupees !== null) {
    discountPaise = Math.min(discountPaise, rupeesToPaise(maxDiscountRupees));
  }
  const maxAllowed = Math.max(0, pricePaise - MIN_PAYABLE_PAISE);
  discountPaise = Math.max(0, Math.min(discountPaise, maxAllowed));
  return {
    originalPaise: pricePaise,
    discountPaise,
    payablePaise: pricePaise - discountPaise,
  };
}

function reject(reason: CouponRejectReason): CouponEvaluation {
  return { ok: false, reason, message: COUPON_REJECT_MESSAGES[reason] };
}

export function evaluateCoupon(
  coupon: CouponRuleInput,
  ctx: CouponEvaluationContext,
): CouponEvaluation {
  if (!coupon.isActive) return reject('INACTIVE');
  if (coupon.validFrom && ctx.now < coupon.validFrom) {
    return reject('NOT_STARTED');
  }
  if (coupon.validTo && ctx.now > coupon.validTo) return reject('EXPIRED');
  if (
    coupon.applicablePlanIds.length > 0 &&
    !coupon.applicablePlanIds.includes(ctx.planCatalogId)
  ) {
    return reject('PLAN_NOT_APPLICABLE');
  }
  if (coupon.usageLimit !== null && ctx.totalRedemptions >= coupon.usageLimit) {
    return reject('USAGE_LIMIT_REACHED');
  }
  if (
    coupon.perAccountLimit !== null &&
    ctx.accountRedemptions >= coupon.perAccountLimit
  ) {
    return reject('ACCOUNT_LIMIT_REACHED');
  }

  const breakdown = computeCouponDiscount({
    pricePaise: ctx.planPricePaise,
    discountPercent: coupon.discountPercent,
    maxDiscountRupees: coupon.maxDiscountRupees,
  });
  if (breakdown.discountPaise <= 0) return reject('NO_DISCOUNT');
  return { ok: true, breakdown };
}
