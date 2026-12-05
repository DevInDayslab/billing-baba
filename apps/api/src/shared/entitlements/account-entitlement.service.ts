import { and, eq } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { getDb } from '../../db/client';
import type { UserRole } from '../../modules/auth/auth.types';
import {
  GST_COMPANY_LIMIT,
  UNLICENSED_OWNED_COMPANY_LIMIT,
  PLAN_DISPLAY_NAMES,
} from '../../modules/subscription/subscription.constants';
import { SubscriptionRepository } from '../../modules/subscription/subscription.repository';
import type {
  AccountEntitlementsResponse,
  SubscriptionPlanCode,
} from '../../modules/subscription/subscription.types';
import { AppError } from '../errors/app-error';

function remainingDays(expiresAt: Date | null | undefined): number | null {
  if (!expiresAt) {
    return null;
  }
  const diffMs = expiresAt.getTime() - Date.now();
  return Math.max(0, Math.ceil(diffMs / (1000 * 60 * 60 * 24)));
}

function isLicensedPlan(
  plan: SubscriptionPlanCode,
  expiresAt: Date | null | undefined,
  status?: AccountEntitlementsResponse['status'],
): boolean {
  if (plan === 'no_plan') {
    return false;
  }
  if (status === 'expired' || status === 'cancelled' || status === 'pending') {
    return false;
  }
  // Pro is always term-based; missing expiry must not grant access.
  if (plan === 'pro') {
    if (!expiresAt) {
      return false;
    }
    return expiresAt.getTime() > Date.now();
  }
  if (!expiresAt) {
    return plan === 'gold' || plan === 'platinum';
  }
  return expiresAt.getTime() > Date.now();
}

export class AccountEntitlementService {
  constructor(private readonly db: Database) {}

  static fromGlobalDb(): AccountEntitlementService {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    return new AccountEntitlementService(db);
  }

  private repo(): SubscriptionRepository {
    return new SubscriptionRepository(this.db);
  }

  async getAccountEntitlements(
    accountId: string,
  ): Promise<AccountEntitlementsResponse> {
    const repo = this.repo();
    const account = await repo.getAccountById(accountId);
    if (!account) {
      throw new AppError('NOT_FOUND', 'Account not found', 404);
    }

    const gstCompanyCount = await repo.countGstCompaniesForOwner(accountId);
    const licensed = isLicensedPlan(
      account.currentPlan,
      account.planExpiresAt,
      account.planStatus,
    );

    const activeSubscription = licensed
      ? await repo.getActiveSubscriptionForAccount(accountId)
      : null;
    const isApple = activeSubscription?.provider === 'apple';

    return {
      provider: activeSubscription ? (isApple ? 'apple' : 'razorpay') : null,
      autoRenews: isApple ? activeSubscription.autoRenew : null,
      environment: isApple ? (activeSubscription.environment ?? null) : null,
      providerStatus: isApple
        ? (activeSubscription.providerStatus ?? null)
        : null,
      licensed,
      plan: account.currentPlan,
      planName: PLAN_DISPLAY_NAMES[account.currentPlan] ?? account.currentPlan,
      status: account.planStatus,
      expiresAt: account.planExpiresAt?.toISOString() ?? null,
      remainingDays: remainingDays(account.planExpiresAt),
      gstCompanyLimit: GST_COMPANY_LIMIT,
      gstCompanyCount,
      maxGstCompaniesReached: gstCompanyCount >= GST_COMPANY_LIMIT,
    };
  }

  async assertAccountLicensed(accountId: string): Promise<void> {
    const entitlements = await this.getAccountEntitlements(accountId);
    if (!entitlements.licensed) {
      throw new AppError(
        'LICENSE_REQUIRED',
        'An active subscription is required to use this feature',
        403,
      );
    }
  }

  async assertCanCreateOwnedBusinessAsUnlicensed(
    accountId: string,
  ): Promise<void> {
    const entitlements = await this.getAccountEntitlements(accountId);
    if (entitlements.licensed) {
      return;
    }
    const ownedCount =
      await this.repo().countOwnedBusinessesForAccount(accountId);
    if (ownedCount >= UNLICENSED_OWNED_COMPANY_LIMIT) {
      throw new AppError(
        'LICENSE_REQUIRED',
        'An active subscription is required to create another company',
        403,
      );
    }
  }

  async assertCanAddGstCompany(
    accountId: string,
    excludeBusinessId?: string,
  ): Promise<void> {
    await this.assertAccountLicensed(accountId);
    const count = await this.repo().countGstCompaniesForOwner(
      accountId,
      excludeBusinessId,
    );
    if (count >= GST_COMPANY_LIMIT) {
      throw new AppError(
        'GST_COMPANY_LIMIT_REACHED',
        `You can register at most ${GST_COMPANY_LIMIT} companies with GST on your plan`,
        403,
      );
    }
  }

  async resolveOwnerAccountIdForBusiness(
    businessId: string,
  ): Promise<string | null> {
    return this.repo().getBusinessOwnerAccountId(businessId);
  }

  async assertBusinessOperational(
    businessId: string,
    _accountId: string,
    _userRole?: UserRole,
  ): Promise<void> {
    const ownerAccountId =
      await this.resolveOwnerAccountIdForBusiness(businessId);
    if (!ownerAccountId) {
      throw new AppError('BUSINESS_NOT_FOUND', 'Business not found', 404);
    }

    await this.assertAccountLicensed(ownerAccountId);
  }

  async assertOwnerRole(userRole?: UserRole, message?: string): Promise<void> {
    if (userRole !== 'owner') {
      throw new AppError(
        'FORBIDDEN',
        message ?? 'Only the business owner can perform this action',
        403,
      );
    }
  }
}

export async function countGstCompaniesForAccount(
  db: Database,
  accountId: string,
  excludeBusinessId?: string,
): Promise<number> {
  return new SubscriptionRepository(db).countGstCompaniesForOwner(
    accountId,
    excludeBusinessId,
  );
}

export { isLicensedPlan };
