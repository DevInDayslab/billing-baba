import { describe, expect, it } from 'bun:test';
import {
  type ApplyContext,
  CODE_ALPHABET,
  computeReward,
  decideApply,
  generateReferralCode,
  normalizeReferralCode,
} from '../../../src/modules/referrals/referral.rules';

const base: ApplyContext = {
  enabled: true,
  codeFound: true,
  referrerAccountId: 'ref',
  refereeAccountId: 'new',
  alreadyReferred: false,
  refereeHasPaid: false,
  refereeAgeDays: 1,
  applyWindowDays: 14,
  referrerWasReferredByReferee: false,
};
const decide = (o: Partial<ApplyContext> = {}) =>
  decideApply({ ...base, ...o });

describe('referral codes', () => {
  it('are BB plus 6 unambiguous characters', () => {
    for (let i = 0; i < 200; i++) {
      const code = generateReferralCode();
      expect(code).toMatch(/^BB[A-Z2-9]{6}$/);
      expect(code.slice(2)).not.toMatch(/[01OI]/);
    }
    expect(CODE_ALPHABET).not.toContain('O');
  });

  it('are normalised for typing quirks', () => {
    expect(normalizeReferralCode(' bb-k7 m2 9x ')).toBe('BBK7M29X');
  });
});

describe('decideApply', () => {
  it('accepts a normal first-time referral', () => {
    expect(decide().ok).toBe(true);
  });
  it('blocks self-referral', () => {
    expect(decide({ referrerAccountId: 'new' })).toMatchObject({
      ok: false,
      reason: 'OWN_CODE',
    });
  });
  it('blocks unknown codes and a disabled programme', () => {
    expect(decide({ codeFound: false, referrerAccountId: null })).toMatchObject(
      { reason: 'CODE_NOT_FOUND' },
    );
    expect(decide({ enabled: false })).toMatchObject({ reason: 'DISABLED' });
  });
  it('allows only one referral per account', () => {
    expect(decide({ alreadyReferred: true })).toMatchObject({
      reason: 'ALREADY_REFERRED',
    });
  });
  it('blocks after the first purchase and after the window', () => {
    expect(decide({ refereeHasPaid: true })).toMatchObject({
      reason: 'ALREADY_PURCHASED',
    });
    expect(decide({ refereeAgeDays: 14.5 })).toMatchObject({
      reason: 'WINDOW_EXPIRED',
    });
    expect(decide({ refereeAgeDays: 14 }).ok).toBe(true);
  });
  it('blocks two accounts referring each other', () => {
    expect(decide({ referrerWasReferredByReferee: true })).toMatchObject({
      reason: 'CIRCULAR',
    });
  });
  it('explains every rejection', () => {
    const r = decide({ alreadyReferred: true });
    expect(!r.ok && r.message.length > 10).toBe(true);
  });
});

describe('computeReward', () => {
  it('pays the configured days when there is no cap', () => {
    expect(
      computeReward({
        rewardDays: 30,
        maxTotalRewardDays: null,
        earnedSoFar: 900,
      }),
    ).toEqual({ days: 30, capped: false });
  });
  it('trims the last reward to the cap, then pays nothing', () => {
    expect(
      computeReward({
        rewardDays: 30,
        maxTotalRewardDays: 100,
        earnedSoFar: 90,
      }),
    ).toEqual({ days: 10, capped: true });
    expect(
      computeReward({
        rewardDays: 30,
        maxTotalRewardDays: 100,
        earnedSoFar: 100,
      }),
    ).toEqual({ days: 0, capped: true });
  });
});
