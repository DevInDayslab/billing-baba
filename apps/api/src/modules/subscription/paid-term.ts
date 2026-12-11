import type {
  SubscriptionPlanCode,
  SubscriptionStatusCode,
} from './subscription.types';

const DAY_MS = 86_400_000;

/**
 * Expiry for a paid purchase. When the account still has an active licence
 * (an advance renewal), the new term is added after the current expiry, so
 * the remaining days — including referral or admin-granted days already on
 * it — are kept instead of being replaced.
 */
export function computePaidTermExpiry(input: {
  paidAt: Date;
  durationDays: number;
  bonusDays: number;
  current: {
    plan: SubscriptionPlanCode;
    status: SubscriptionStatusCode;
    expiresAt: Date | null;
  };
}): { expiresAt: Date; carriedOverFrom: Date | null } {
  const { paidAt, durationDays, bonusDays, current } = input;
  const stillLicensed =
    current.plan !== 'no_plan' &&
    current.status === 'active' &&
    current.expiresAt !== null &&
    current.expiresAt.getTime() > paidAt.getTime();

  const base = stillLicensed ? (current.expiresAt as Date) : paidAt;
  return {
    expiresAt: new Date(base.getTime() + (durationDays + bonusDays) * DAY_MS),
    carriedOverFrom: stillLicensed ? new Date(base.getTime()) : null,
  };
}
