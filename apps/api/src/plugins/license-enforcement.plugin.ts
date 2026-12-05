import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../config/app_config';
import { createRequireLicensedAccount } from '../middleware/require-licensed-account.middleware';

const EXEMPT_PREFIXES = [
  '/health',
  '/auth',
  '/subscription',
  '/referrals',
  '/public/',
  '/gstin/',
] as const;

const EXEMPT_EXACT = new Set([
  '/businesses',
  '/business/profile',
  '/collaboration/companies/shared',
  '/collaboration/companies/invitations',
]);

/** POST routes that only register devices or return pull cursors — no business writes. */
const READ_ONLY_WRITE_PATHS = new Set(['/sync/bootstrap', '/sync/devices']);

function normalizeRoutePath(prefix: string | undefined, url: string): string {
  const pathOnly = url.split('?')[0] ?? url;
  const normalizedUrl = pathOnly.startsWith('/') ? pathOnly : `/${pathOnly}`;
  if (!prefix) {
    return normalizedUrl;
  }
  const normalizedPrefix = prefix.endsWith('/') ? prefix.slice(0, -1) : prefix;
  if (normalizedUrl === '/') {
    return normalizedPrefix;
  }
  return `${normalizedPrefix}${normalizedUrl}`;
}

export function normalizeHttpPathForLicenseCheck(urlPath: string): string {
  const path = urlPath.split('?')[0] ?? '';
  const markers = ['/api/v1', '/api'];
  for (const marker of markers) {
    if (path.startsWith(marker)) {
      const relative = path.slice(marker.length);
      return relative.length > 0 ? relative : '/';
    }
  }
  return path;
}

function isLicenseExempt(relativePath: string, method: string): boolean {
  if (method === 'OPTIONS') {
    return true;
  }

  // Unlicensed accounts may read cloud data (GET/HEAD); mutations stay gated.
  if (method === 'GET' || method === 'HEAD') {
    return true;
  }

  if (READ_ONLY_WRITE_PATHS.has(relativePath)) {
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

/** Request-time check (uses full URL path; reliable when onRoute prefix is missing). */
export function isLicenseExemptRequest(
  method: string,
  requestUrl: string,
): boolean {
  const relative = normalizeHttpPathForLicenseCheck(requestUrl);
  return isLicenseExempt(relative, method.toUpperCase());
}

function routeUsesAuthenticate(preHandler: unknown): boolean {
  if (!preHandler) {
    return false;
  }
  const list = Array.isArray(preHandler) ? preHandler : [preHandler];
  return list.some(
    (handler) =>
      typeof handler === 'function' &&
      (handler.name === 'authenticate' ||
        handler.name === 'bound authenticate'),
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
    const path = normalizeRoutePath(
      routeOptions.prefix as string | undefined,
      url,
    );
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
