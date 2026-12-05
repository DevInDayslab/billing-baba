import { describe, expect, it } from 'bun:test';
import {
  type CouponEvaluationContext,
  type CouponRuleInput,
  computeCouponDiscount,
  evaluateCoupon,
  normalizeCouponCode,
} from '../../../src/modules/coupons/coupon.rules';

const PLAN_A = '11111111-1111-1111-1111-111111111111';
const PLAN_B = '22222222-2222-2222-2222-222222222222';
const NOW = new Date('2026-06-15T10:00:00Z');

const baseCoupon: CouponRuleInput = {
  id: 'c1',
  code: 'SAVE20',
  discountPercent: 20,
  maxDiscountRupees: null,
  isActive: true,
  validFrom: null,
  validTo: null,
  usageLimit: null,
  perAccountLimit: 1,
  applicablePlanIds: [],
};

const baseCtx: CouponEvaluationContext = {
  now: NOW,
  planCatalogId: PLAN_A,
  planPricePaise: 99_900,
  totalRedemptions: 0,
  accountRedemptions: 0,
};

function run(
  coupon: Partial<CouponRuleInput> = {},
  ctx: Partial<CouponEvaluationContext> = {},
) {
  return evaluateCoupon({ ...baseCoupon, ...coupon }, { ...baseCtx, ...ctx });
}

describe('normalizeCouponCode', () => {
  it('is case-insensitive and strips whitespace', () => {
    expect(normalizeCouponCode('  save 20 ')).toBe('SAVE20');
  });
});

describe('computeCouponDiscount', () => {
  it('applies percentage in paise', () => {
    expect(
      computeCouponDiscount({
        pricePaise: 99_900,
        discountPercent: 20,
        maxDiscountRupees: null,
      }),
    ).toEqual({
      originalPaise: 99_900,
      discountPaise: 19_980,
      payablePaise: 79_920,
    });
  });

  it('respects the max discount cap', () => {
    const result = computeCouponDiscount({
      pricePaise: 99_900,
      discountPercent: 50,
      maxDiscountRupees: 100,
    });
    expect(result.discountPaise).toBe(10_000);
    expect(result.payablePaise).toBe(89_900);
  });

  it('never drops payable below ₹1', () => {
    const result = computeCouponDiscount({
      pricePaise: 10_000,
      discountPercent: 99.99,
      maxDiscountRupees: null,
    });
    expect(result.payablePaise).toBe(100);
  });

  it('rounds fractional paise', () => {
    const result = computeCouponDiscount({
      pricePaise: 33_333,
      discountPercent: 12.5,
      maxDiscountRupees: null,
    });
    expect(Number.isInteger(result.discountPaise)).toBe(true);
    expect(result.discountPaise).toBe(4_167);
  });
});

describe('evaluateCoupon', () => {
  it('accepts a valid coupon and returns the breakdown', () => {
    const result = run();
    expect(result).toEqual({
      ok: true,
      breakdown: {
        originalPaise: 99_900,
        discountPaise: 19_980,
        payablePaise: 79_920,
      },
    });
  });

  it('rejects inactive coupons', () => {
    expect(run({ isActive: false })).toMatchObject({
      ok: false,
      reason: 'INACTIVE',
    });
  });

  it('rejects before validFrom and after validTo', () => {
    expect(run({ validFrom: new Date('2026-07-01T00:00:00Z') })).toMatchObject({
      reason: 'NOT_STARTED',
    });
    expect(run({ validTo: new Date('2026-06-01T00:00:00Z') })).toMatchObject({
      reason: 'EXPIRED',
    });
  });

  it('accepts exactly at the validity boundaries', () => {
    expect(run({ validFrom: NOW, validTo: NOW }).ok).toBe(true);
  });

  it('enforces plan applicability (empty list means all plans)', () => {
    expect(run({ applicablePlanIds: [PLAN_B] })).toMatchObject({
      reason: 'PLAN_NOT_APPLICABLE',
    });
    expect(run({ applicablePlanIds: [PLAN_A, PLAN_B] }).ok).toBe(true);
  });

  it('enforces the total usage limit', () => {
    expect(run({ usageLimit: 5 }, { totalRedemptions: 4 }).ok).toBe(true);
    expect(run({ usageLimit: 5 }, { totalRedemptions: 5 })).toMatchObject({
      reason: 'USAGE_LIMIT_REACHED',
    });
  });

  it('enforces the per-account limit', () => {
    expect(run({ perAccountLimit: 2 }, { accountRedemptions: 1 }).ok).toBe(
      true,
    );
    expect(
      run({ perAccountLimit: 1 }, { accountRedemptions: 1 }),
    ).toMatchObject({
      reason: 'ACCOUNT_LIMIT_REACHED',
    });
  });

  it('treats null limits as unlimited', () => {
    expect(
      run(
        { usageLimit: null, perAccountLimit: null },
        { totalRedemptions: 9_999, accountRedemptions: 9_999 },
      ).ok,
    ).toBe(true);
  });

  it('rejects a coupon that would give no discount', () => {
    expect(run({}, { planPricePaise: 100 })).toMatchObject({
      reason: 'NO_DISCOUNT',
    });
  });

  it('returns a human message with every rejection', () => {
    const result = run({ isActive: false });
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.message.length).toBeGreaterThan(5);
  });
});
