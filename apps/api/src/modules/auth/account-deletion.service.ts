import { timingSafeEqual } from 'node:crypto';
import type { FastifyBaseLogger } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import {
  accountDeletedError,
  forgetKnownAccount,
  rememberAccountDeletionState,
} from '../../middleware/account-existence';
import { isSignedInAfterDeletionRequest } from '../../middleware/auth.middleware';
import { resolveStorageProvider } from '../../providers/storage/create-storage-provider';
import { AppError } from '../../shared/errors/app-error';
import type { PurgedStorageObject } from './account-purge';
import { AuthRepository } from './auth.repository';
import type { AccountDeletionVerification } from './auth.schema';
import type { JwtAccessPayload } from './auth.types';
import {
  resolveIndianTenDigitMobile,
  verifyMsg91WidgetAccessToken,
} from './msg91-widget.service';

/**
 * Cooling-off period between asking for deletion and the account being
 * erased. Long enough for the owner to notice and cancel (e.g. a stolen
 * phone); stated to the user in the app. See docs/account-deletion.md.
 */
export const ACCOUNT_DELETION_GRACE_DAYS = 7;

/** Token the app's local mock OTP returns; accepted only with dev login on. */
const DEV_MOCK_OTP_TOKEN = 'mock-otp-verified';

const MAX_FAILED_VERIFICATIONS_PER_MINUTE = 10;

export type AccountDeletionStatus = {
  scheduled_deletion_at: string | null;
  deletion_requested_at: string | null;
  grace_days: number;
};

/** Recent failed OTP checks per account (process-local throttle). */
const failedVerifications = new Map<string, number[]>();

export class AccountDeletionService {
  private readonly repository: AuthRepository;

  constructor(private readonly config: AppConfig) {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    this.repository = new AuthRepository(db);
  }

  async getStatus(accountId: string): Promise<AccountDeletionStatus> {
    const pending = await this.repository.findAccountDeletion(accountId);
    return {
      scheduled_deletion_at: pending?.scheduledAt.toISOString() ?? null,
      deletion_requested_at: pending?.requestedAt?.toISOString() ?? null,
      grace_days: ACCOUNT_DELETION_GRACE_DAYS,
    };
  }

  /**
   * Schedules the account for deletion after the cooling-off period, once the
   * owner has proved control of the account's mobile number with an OTP.
   *
   * The account cannot be used while it waits: every device is signed out,
   * and a new sign-in can only cancel the deletion or sign out again.
   */
  async requestDeletion(
    accountId: string,
    verification: AccountDeletionVerification,
  ): Promise<AccountDeletionStatus> {
    await this.verifyOwner(accountId, verification);

    const now = new Date();
    const scheduledAt = new Date(now);
    scheduledAt.setDate(scheduledAt.getDate() + ACCOUNT_DELETION_GRACE_DAYS);
    await this.repository.scheduleAccountDeletion(accountId, scheduledAt, now);
    const status = await this.getStatus(accountId);
    const requestedAt = status.deletion_requested_at
      ? new Date(status.deletion_requested_at)
      : now;
    rememberAccountDeletionState(accountId, requestedAt);
    await this.repository.revokeAllSessions(accountId, new Date());
    return status;
  }

  /**
   * Cancels a pending deletion. Needs proof of ownership like the request:
   * an OTP, or a session signed in (with an OTP) after the request was made,
   * since every older session was signed out by the request.
   */
  async cancelDeletion(
    accountId: string,
    verification: AccountDeletionVerification | null,
    session?: JwtAccessPayload,
  ): Promise<AccountDeletionStatus> {
    if (verification) {
      await this.verifyOwner(accountId, verification);
    } else {
      const pending = await this.repository.findAccountDeletion(accountId);
      const signedInSince =
        pending != null &&
        session != null &&
        isSignedInAfterDeletionRequest(
          session,
          pending.requestedAt ?? new Date(0),
        );
      if (pending != null && !signedInSince) {
        throw new AppError(
          'OTP_REQUIRED',
          'Verify your mobile number with an OTP to continue.',
          400,
        );
      }
    }

    const cancelled = await this.repository.cancelAccountDeletion(accountId);
    if (!cancelled) {
      throw new AppError(
        'DELETION_NOT_SCHEDULED',
        'This account is not scheduled for deletion.',
        409,
      );
    }
    rememberAccountDeletionState(accountId, null);
    return this.getStatus(accountId);
  }

  /** Erases every account whose cooling-off period has ended. */
  async purgeDueDeletions(log: FastifyBaseLogger): Promise<number> {
    const storage = resolveStorageProvider(this.config);
    let purged = 0;

    for (const accountId of await this.repository.findDueAccountDeletionIds()) {
      let objects: PurgedStorageObject[] | null;
      try {
        objects = await this.repository.purgeAccountIfDue(accountId);
      } catch (error) {
        // One failing account must not block the others; retried next run.
        log.error(
          { err: error, accountId },
          'account deletion: failed to erase account',
        );
        continue;
      }
      if (!objects) continue;

      forgetKnownAccount(accountId);
      purged += 1;
      log.info({ accountId }, 'account deletion: account erased');

      // Files are removed after commit; failures are logged for follow-up.
      for (const { storageKey } of objects) {
        try {
          if (!storage) throw new Error('Storage is not configured');
          await storage.delete(storageKey);
        } catch (error) {
          log.error(
            { err: error, storageKey },
            'account deletion: failed to delete stored object',
          );
        }
      }
    }

    return purged;
  }

  /**
   * Proves the caller controls the account's registered mobile number: an
   * MSG91 OTP access token for that number, or the App Review OTP for the
   * App Review account. A signed-in session alone is never enough.
   */
  private async verifyOwner(
    accountId: string,
    verification: AccountDeletionVerification,
  ): Promise<void> {
    this.throttle(accountId);

    const account = await this.repository.findAccountById(accountId);
    if (!account) {
      throw accountDeletedError();
    }
    const accountMobile = resolveIndianTenDigitMobile(account.phone);

    if (verification.review_otp != null) {
      const expectedPhone = this.config.reviewLoginPhone;
      const expectedOtp = this.config.reviewLoginOtp;
      const isReviewAccount =
        expectedPhone != null &&
        accountMobile != null &&
        resolveIndianTenDigitMobile(expectedPhone) === accountMobile;
      if (!isReviewAccount || !expectedOtp) {
        this.fail(accountId, 'OTP_INVALID', 'Invalid OTP.');
      }
      const given = Buffer.from(verification.review_otp);
      const expected = Buffer.from(expectedOtp);
      if (
        given.length !== expected.length ||
        !timingSafeEqual(given, expected)
      ) {
        this.fail(accountId, 'OTP_INVALID', 'Invalid OTP.');
      }
      return;
    }

    const token = verification.access_token ?? '';
    if (this.config.enableDevLogin && token === DEV_MOCK_OTP_TOKEN) {
      return;
    }

    const authKey = this.config.msg91AuthKey;
    if (!authKey) {
      throw new AppError(
        'AUTH_NOT_CONFIGURED',
        'MSG91 auth key is not configured',
        503,
      );
    }

    let verifiedPhone: string;
    try {
      verifiedPhone = await verifyMsg91WidgetAccessToken(
        token,
        authKey,
        accountMobile,
      );
    } catch (error) {
      if (error instanceof AppError && error.statusCode >= 500) throw error;
      this.fail(accountId, 'OTP_INVALID', 'The OTP could not be verified.');
    }

    if (
      accountMobile == null ||
      resolveIndianTenDigitMobile(verifiedPhone) !== accountMobile
    ) {
      this.fail(
        accountId,
        'OTP_PHONE_MISMATCH',
        "The OTP was not sent to this account's mobile number.",
      );
    }
  }

  private throttle(accountId: string): void {
    const now = Date.now();
    const recent = (failedVerifications.get(accountId) ?? []).filter(
      (at) => now - at < 60_000,
    );
    failedVerifications.set(accountId, recent);
    if (recent.length >= MAX_FAILED_VERIFICATIONS_PER_MINUTE) {
      throw new AppError(
        'RATE_LIMITED',
        'Too many attempts. Wait a minute and try again.',
        429,
      );
    }
  }

  private fail(accountId: string, code: string, message: string): never {
    const recent = failedVerifications.get(accountId) ?? [];
    recent.push(Date.now());
    failedVerifications.set(accountId, recent);
    throw new AppError(code, message, 403);
  }
}
