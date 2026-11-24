import type {
  JWSRenewalInfoDecodedPayload,
  JWSTransactionDecodedPayload,
} from '@apple/app-store-server-library';

export type AppleProviderStatus =
  | 'active'
  | 'grace'
  | 'billing_retry'
  | 'expired'
  | 'revoked';

export type AppleState = {
  /** Value for `subscriptions.status`. */
  status: 'active' | 'expired' | 'cancelled';
  providerStatus: AppleProviderStatus;
  /** Expiry used for entitlement (grace period expiry while in grace). */
  effectiveExpiry: Date | null;
  graceExpiresAt: Date | null;
  /** null = unknown (renewal info not supplied) */
  autoRenew: boolean | null;
  refundedAt: Date | null;
  cancelledAt: Date | null;
};

const REVOKING = new Set(['REFUND', 'REVOKE']);
const EXPIRING = new Set(['EXPIRED', 'GRACE_PERIOD_EXPIRED']);

/**
 * Pure mapping from Apple's signed data to our normalized subscription state.
 * Entitlement is derived from Apple's dates; client-supplied state is never used.
 */
export function deriveAppleState(input: {
  transaction: JWSTransactionDecodedPayload;
  renewalInfo?: JWSRenewalInfoDecodedPayload | null;
  notificationType?: string | null;
  subtype?: string | null;
  now: Date;
}): AppleState {
  const { transaction, renewalInfo, notificationType, subtype, now } = input;
  const expires = transaction.expiresDate
    ? new Date(transaction.expiresDate)
    : null;
  const graceUntil = renewalInfo?.gracePeriodExpiresDate
    ? new Date(renewalInfo.gracePeriodExpiresDate)
    : null;

  let autoRenew: boolean | null = null;
  if (renewalInfo?.autoRenewStatus !== undefined) {
    autoRenew = Number(renewalInfo.autoRenewStatus) === 1;
  }
  if (notificationType === 'DID_CHANGE_RENEWAL_STATUS') {
    if (subtype === 'AUTO_RENEW_DISABLED') autoRenew = false;
    if (subtype === 'AUTO_RENEW_ENABLED') autoRenew = true;
  }
  const cancelledAt = autoRenew === false ? now : null;

  if (
    transaction.revocationDate ||
    (notificationType && REVOKING.has(notificationType))
  ) {
    return {
      status: 'cancelled',
      providerStatus: 'revoked',
      effectiveExpiry: null,
      graceExpiresAt: null,
      autoRenew: false,
      refundedAt: transaction.revocationDate
        ? new Date(transaction.revocationDate)
        : now,
      cancelledAt: now,
    };
  }

  if (notificationType && EXPIRING.has(notificationType)) {
    return {
      status: 'expired',
      providerStatus: 'expired',
      effectiveExpiry: expires,
      graceExpiresAt: null,
      autoRenew: false,
      refundedAt: null,
      cancelledAt: now,
    };
  }

  if (notificationType === 'DID_FAIL_TO_RENEW') {
    if (subtype === 'GRACE_PERIOD' && graceUntil && graceUntil > now) {
      return {
        status: 'active',
        providerStatus: 'grace',
        effectiveExpiry: graceUntil,
        graceExpiresAt: graceUntil,
        autoRenew,
        refundedAt: null,
        cancelledAt,
      };
    }
    return {
      status: 'expired',
      providerStatus: 'billing_retry',
      effectiveExpiry: expires,
      graceExpiresAt: null,
      autoRenew,
      refundedAt: null,
      cancelledAt,
    };
  }

  if (expires && expires > now) {
    return {
      status: 'active',
      providerStatus: 'active',
      effectiveExpiry: expires,
      graceExpiresAt: null,
      autoRenew,
      refundedAt: null,
      cancelledAt,
    };
  }

  if (graceUntil && graceUntil > now) {
    return {
      status: 'active',
      providerStatus: 'grace',
      effectiveExpiry: graceUntil,
      graceExpiresAt: graceUntil,
      autoRenew,
      refundedAt: null,
      cancelledAt,
    };
  }

  return {
    status: 'expired',
    providerStatus: renewalInfo?.isInBillingRetryPeriod
      ? 'billing_retry'
      : 'expired',
    effectiveExpiry: expires,
    graceExpiresAt: null,
    autoRenew,
    refundedAt: null,
    cancelledAt,
  };
}

export function isEntitled(state: AppleState, now: Date): boolean {
  return (
    state.status === 'active' &&
    state.effectiveExpiry !== null &&
    state.effectiveExpiry > now
  );
}
