import { describe, expect, test } from 'bun:test';
import { computePaidTermExpiry } from '../../../src/modules/subscription/paid-term';

const DAY = 86_400_000;
const paidAt = new Date('2026-12-10T10:00:00Z');

describe('computePaidTermExpiry', () => {
  test('no current plan: term starts at payment', () => {
    const r = computePaidTermExpiry({
      paidAt,
      durationDays: 180,
      bonusDays: 0,
      current: { plan: 'no_plan', status: 'active', expiresAt: null },
    });
    expect(r.expiresAt.getTime()).toBe(paidAt.getTime() + 180 * DAY);
    expect(r.carriedOverFrom).toBeNull();
  });

  test('advance renewal: 1 year left + 6 months bought = 1.5 years', () => {
    const currentExpiry = new Date(paidAt.getTime() + 365 * DAY);
    const r = computePaidTermExpiry({
      paidAt,
      durationDays: 180,
      bonusDays: 0,
      current: { plan: 'pro', status: 'active', expiresAt: currentExpiry },
    });
    expect(r.expiresAt.getTime()).toBe(paidAt.getTime() + (365 + 180) * DAY);
    expect(r.carriedOverFrom?.getTime()).toBe(currentExpiry.getTime());
  });

  test('referral bonus days stack on top of the carried-over term', () => {
    const currentExpiry = new Date(paidAt.getTime() + 10 * DAY);
    const r = computePaidTermExpiry({
      paidAt,
      durationDays: 30,
      bonusDays: 30,
      current: { plan: 'pro', status: 'active', expiresAt: currentExpiry },
    });
    expect(r.expiresAt.getTime()).toBe(paidAt.getTime() + 70 * DAY);
  });

  test('already-expired plan: nothing to carry over', () => {
    const r = computePaidTermExpiry({
      paidAt,
      durationDays: 30,
      bonusDays: 0,
      current: {
        plan: 'pro',
        status: 'active',
        expiresAt: new Date(paidAt.getTime() - DAY),
      },
    });
    expect(r.expiresAt.getTime()).toBe(paidAt.getTime() + 30 * DAY);
    expect(r.carriedOverFrom).toBeNull();
  });

  test('cancelled or expired status: nothing to carry over', () => {
    for (const status of ['cancelled', 'expired', 'pending'] as const) {
      const r = computePaidTermExpiry({
        paidAt,
        durationDays: 30,
        bonusDays: 0,
        current: {
          plan: 'pro',
          status,
          expiresAt: new Date(paidAt.getTime() + 100 * DAY),
        },
      });
      expect(r.carriedOverFrom).toBeNull();
      expect(r.expiresAt.getTime()).toBe(paidAt.getTime() + 30 * DAY);
    }
  });
});
