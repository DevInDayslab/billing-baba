import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../config/app_config';
import { createRequireLicensedAccount } from '../middleware/require-licensed-account.middleware';

const EXEMPT_PREFIXES = [
  '/health',
  '/auth',
  '/subscription',
  '/public/',
  '/gstin/',
] as const;

const EXEMPT_EXACT = new Set([
  '/businesses',
  '/collaboration/companies/shared',
  '/collaboration/companies/invitations',
]);

function isLicenseExempt(relativePath: string, method: string): boolean {
  if (method === 'OPTIONS') {
    return true;
  }

  for (const prefix of EXEMPT_PREFIXES) {
    if (relativePath.startsWith(prefix)) {
      return true;
    }
  }

  if (EXEMPT_EXACT.has(relativePath) && method === 'GET') {
    return true;
  }

  if (
    method === 'GET' &&
    relativePath.startsWith('/collaboration/invitations/') &&
    !relativePath.endsWith('/accept') &&
    !relativePath.endsWith('/reject')
  ) {
    return true;
  }

  return false;
}

function routeUsesAuthenticate(preHandler: unknown): boolean {
  if (!preHandler) {
    return false;
  }
  const list = Array.isArray(preHandler) ? preHandler : [preHandler];
  return list.some(
    (handler) =>
      typeof handler === 'function' &&
      (handler.name === 'authenticate' || handler.name === 'bound authenticate'),
  );
}

export function registerLicenseEnforcementHook(
  app: FastifyInstance,
  config: AppConfig,
): void {
  const requireLicensedAccount = createRequireLicensedAccount(config);

  app.addHook('onRoute', (routeOptions) => {
    if (!config.enforceAccountLicense) {
      return;
    }

    const url = (routeOptions.url as string | undefined) ?? '';
    const path = url.split('?')[0] ?? url;
    const method = (
      (routeOptions.method as string | undefined) ?? 'GET'
    ).toUpperCase();

    if (isLicenseExempt(path, method)) {
      return;
    }

    if (!routeUsesAuthenticate(routeOptions.preHandler)) {
      return;
    }

    const existing = routeOptions.preHandler;
    const handlers = Array.isArray(existing)
      ? existing
      : existing
        ? [existing]
        : [];

    routeOptions.preHandler = [...handlers, requireLicensedAccount];
  });
}
