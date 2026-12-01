/**
 * Pure referral rules (no I/O) so every fraud and reward rule is unit-testable.
 * Product rules: docs/phase-2-scope.md section 3.4.
 */
import { randomInt } from 'node:crypto';

/** No 0/O/1/I so codes survive being read out over the phone or typed from a screenshot. */
export const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const CODE_PREFIX = 'BB';
export const CODE_RANDOM_LENGTH = 6;

export function generateReferralCode(
  pick: (max: number) => number = (max) => randomInt(max),
): string {
  let out = CODE_PREFIX;
  for (let i = 0; i < CODE_RANDOM_LENGTH; i++) {
    out += CODE_ALPHABET[pick(CODE_ALPHABET.length)];
  }
  return out;
}

/** People type codes with spaces, dashes and lower case. */
export function normalizeReferralCode(raw: string): string {
  return raw.replace(/[\s-]+/g, '').toUpperCase();
}

export type ApplyRejectReason =
  | 'DISABLED'
  | 'CODE_NOT_FOUND'
  | 'OWN_CODE'
  | 'ALREADY_REFERRED'
  | 'ALREADY_PURCHASED'
  | 'WINDOW_EXPIRED'
  | 'CIRCULAR';

export const APPLY_MESSAGES: Record<ApplyRejectReason, string> = {
  DISABLED: 'Referrals are not available right now.',
  CODE_NOT_FOUND: 'This referral code is not valid.',
  OWN_CODE: 'You cannot use your own referral code.',
  ALREADY_REFERRED: 'A referral code has already been applied to your account.',
  ALREADY_PURCHASED:
    'Referral codes can only be added before your first purchase.',
  WINDOW_EXPIRED: 'The time to add a referral code has passed.',
  CIRCULAR: 'This referral code cannot be used.',
};

export type ApplyContext = {
  enabled: boolean;
  codeFound: boolean;
  referrerAccountId: string | null;
  refereeAccountId: string;
  alreadyReferred: boolean;
  refereeHasPaid: boolean;
  refereeAgeDays: number;
  applyWindowDays: number;
  /** The would-be referrer was themselves referred by the referee. */
  referrerWasReferredByReferee: boolean;
};

export type ApplyDecision =
  | { ok: true }
  | { ok: false; reason: ApplyRejectReason; message: string };

const no = (reason: ApplyRejectReason): ApplyDecision => ({
  ok: false,
  reason,
  message: APPLY_MESSAGES[reason],
});

export function decideApply(ctx: ApplyContext): ApplyDecision {
  if (!ctx.enabled) return no('DISABLED');
  if (!ctx.codeFound || !ctx.referrerAccountId) return no('CODE_NOT_FOUND');
  if (ctx.referrerAccountId === ctx.refereeAccountId) return no('OWN_CODE');
  if (ctx.alreadyReferred) return no('ALREADY_REFERRED');
  if (ctx.refereeHasPaid) return no('ALREADY_PURCHASED');
  if (ctx.refereeAgeDays > ctx.applyWindowDays) return no('WINDOW_EXPIRED');
  if (ctx.referrerWasReferredByReferee) return no('CIRCULAR');
  return { ok: true };
}

/** Days actually earned for one more referral, honouring the optional per-referrer cap. */
export function computeReward(input: {
  rewardDays: number;
  maxTotalRewardDays: number | null;
  earnedSoFar: number;
}): { days: number; capped: boolean } {
  const { rewardDays, maxTotalRewardDays, earnedSoFar } = input;
  if (maxTotalRewardDays === null) return { days: rewardDays, capped: false };
  const room = Math.max(0, maxTotalRewardDays - earnedSoFar);
  const days = Math.min(rewardDays, room);
  return { days, capped: days < rewardDays };
}
