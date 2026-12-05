import { describe, expect, test } from 'bun:test';
import type {
  JWSRenewalInfoDecodedPayload,
  JWSTransactionDecodedPayload,
} from '@apple/app-store-server-library';
import {
  deriveAppleState,
  isEntitled,
} from '../../../src/modules/subscription/apple/apple-state';

const now = new Date('2026-06-01T00:00:00Z');
const day = 24 * 60 * 60 * 1000;

function tx(
  overrides: Partial<JWSTransactionDecodedPayload> = {},
): JWSTransactionDecodedPayload {
  return {
    originalTransactionId: '1000',
    transactionId: '1001',
    productId: 'bb.pro.1m',
    purchaseDate: now.getTime() - 5 * day,
    expiresDate: now.getTime() + 25 * day,
    ...overrides,
  } as JWSTransactionDecodedPayload;
}

describe('deriveAppleState', () => {
  test('renewal / initial purchase: active until expiresDate', () => {
    const state = deriveAppleState({ transaction: tx(), now });
    expect(state.status).toBe('active');
    expect(state.providerStatus).toBe('active');
    expect(isEntitled(state, now)).toBe(true);
  });

  test('expiration: expired and not entitled', () => {
    const state = deriveAppleState({
      transaction: tx({ expiresDate: now.getTime() - day }),
      notificationType: 'EXPIRED',
      now,
    });
    expect(state.status).toBe('expired');
    expect(isEntitled(state, now)).toBe(false);
  });

  test('refund / revoke: cancelled immediately even if period remains', () => {
    const state = deriveAppleState({
      transaction: tx({ revocationDate: now.getTime() }),
      notificationType: 'REFUND',
      now,
    });
    expect(state.status).toBe('cancelled');
    expect(state.providerStatus).toBe('revoked');
    expect(state.refundedAt).not.toBeNull();
    expect(isEntitled(state, now)).toBe(false);
  });

  test('failed renewal in grace period stays entitled until grace expiry', () => {
    const graceEnd = now.getTime() + 16 * day;
    const state = deriveAppleState({
      transaction: tx({ expiresDate: now.getTime() - day }),
      renewalInfo: {
        gracePeriodExpiresDate: graceEnd,
      } as JWSRenewalInfoDecodedPayload,
      notificationType: 'DID_FAIL_TO_RENEW',
      subtype: 'GRACE_PERIOD',
      now,
    });
    expect(state.providerStatus).toBe('grace');
    expect(state.effectiveExpiry?.getTime()).toBe(graceEnd);
    expect(isEntitled(state, now)).toBe(true);
  });

  test('failed renewal without grace is billing retry and not entitled', () => {
    const state = deriveAppleState({
      transaction: tx({ expiresDate: now.getTime() - day }),
      notificationType: 'DID_FAIL_TO_RENEW',
      now,
    });
    expect(state.providerStatus).toBe('billing_retry');
    expect(isEntitled(state, now)).toBe(false);
  });

  test('auto-renew disabled keeps access until the paid period ends', () => {
    const state = deriveAppleState({
      transaction: tx(),
      notificationType: 'DID_CHANGE_RENEWAL_STATUS',
      subtype: 'AUTO_RENEW_DISABLED',
      now,
    });
    expect(state.autoRenew).toBe(false);
    expect(isEntitled(state, now)).toBe(true);
  });
});
