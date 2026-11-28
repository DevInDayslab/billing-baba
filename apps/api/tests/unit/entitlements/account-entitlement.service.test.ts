import { describe, expect, it } from 'bun:test';
import { isLicensedPlan } from '../../../src/shared/entitlements/account-entitlement.service';

describe('isLicensedPlan', () => {
  it('returns false for no_plan', () => {
    expect(isLicensedPlan('no_plan', null)).toBe(false);
  });

  it('returns true for pro with future expiry', () => {
    const future = new Date(Date.now() + 86_400_000);
    expect(isLicensedPlan('pro', future)).toBe(true);
  });

  it('returns false for pro with past expiry', () => {
    const past = new Date(Date.now() - 86_400_000);
    expect(isLicensedPlan('pro', past)).toBe(false);
  });

  it('returns false for pro without expiry', () => {
    expect(isLicensedPlan('pro', null)).toBe(false);
  });

  it('returns false when plan status is expired', () => {
    const future = new Date(Date.now() + 86_400_000);
    expect(isLicensedPlan('pro', future, 'expired')).toBe(false);
  });

  it('returns false for cancelled pro even with future expiry', () => {
    const future = new Date(Date.now() + 86_400_000);
    expect(isLicensedPlan('pro', future, 'cancelled')).toBe(false);
  });
});
