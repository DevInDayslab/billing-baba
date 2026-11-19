import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../config/app_config';
import { AppError } from '../shared/errors/app-error';
import { AccountEntitlementService } from '../shared/entitlements/account-entitlement.service';
import {
  isLicenseExemptRequest,
  normalizeHttpPathForLicenseCheck,
} from '../plugins/license-enforcement.plugin';

export function createRequireLicensedAccount(config: AppConfig) {
  return async function requireLicensedAccount(
    request: FastifyRequest,
    _reply: FastifyReply,
  ): Promise<void> {
    if (!config.enforceAccountLicense) {
      return;
    }

    if (isLicenseExemptRequest(request.method, request.url)) {
      return;
    }

    const accountId = request.accountId;
    if (!accountId) {
      throw new AppError('UNAUTHORIZED', 'Account not found in token', 401);
    }

    const entitlements = AccountEntitlementService.fromGlobalDb();
    if (request.businessId) {
      await entitlements.assertBusinessOperational(
        request.businessId,
        accountId,
        request.role,
      );
      return;
    }

    const relativePath = normalizeHttpPathForLicenseCheck(request.url);
    if (
      request.method.toUpperCase() === 'POST' &&
      relativePath === '/businesses'
    ) {
      await entitlements.assertCanCreateOwnedBusinessAsUnlicensed(accountId);
      return;
    }

    await entitlements.assertAccountLicensed(accountId);
  };
}

export function createRequireOwnerRole() {
  return async function requireOwnerRole(
    request: FastifyRequest,
    _reply: FastifyReply,
  ): Promise<void> {
    if (request.role !== 'owner') {
      throw new AppError(
        'FORBIDDEN',
        'Only the business owner can perform this action',
        403,
      );
    }
  };
}
