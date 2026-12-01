import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AdminConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { toPrincipal } from './admin.auth.service';
import type { AdminPermission } from './admin.permissions';
import { AdminRepository } from './admin.repository';
import {
  type AdminTokenPayload,
  type AdminTokenPurpose,
  verifyAdminToken,
} from './admin.security';
import type { AdminActor } from './admin.types';

export function adminActor(request: FastifyRequest): AdminActor {
  const forwarded = request.headers['x-forwarded-for'];
  const first = (Array.isArray(forwarded) ? forwarded[0] : forwarded)
    ?.split(',')[0]
    ?.trim();
  return {
    id: request.admin?.id ?? null,
    email: request.admin?.email ?? null,
    ip: first || request.ip || null,
    userAgent:
      typeof request.headers['user-agent'] === 'string'
        ? request.headers['user-agent']
        : null,
  };
}

/** Reads and cryptographically verifies a Bearer token of the expected purpose. */
export function readAdminToken(
  request: FastifyRequest,
  config: AdminConfig,
  purpose: AdminTokenPurpose,
): AdminTokenPayload {
  const header = request.headers.authorization;
  const token = header?.startsWith('Bearer ') ? header.slice(7).trim() : '';
  const payload = token
    ? verifyAdminToken(config.jwtSecret, token, purpose)
    : null;
  if (!payload) {
    throw new AppError('UNAUTHORIZED', 'Invalid or expired session.', 401);
  }
  return payload;
}

export type AdminGuardOptions = {
  /** All listed permissions are required. */
  permissions?: AdminPermission[];
  /** Routes an admin may use while a password change is pending. */
  allowPasswordChange?: boolean;
};

/**
 * Server-side gate for every admin route. The principal and its permissions
 * are re-read from the database on each request, so role changes,
 * deactivation and password resets take effect immediately.
 */
export function createAdminGuard(config: AdminConfig | null) {
  return (options: AdminGuardOptions = {}) =>
    async (request: FastifyRequest, _reply: FastifyReply): Promise<void> => {
      if (!config) {
        throw new AppError(
          'ADMIN_NOT_CONFIGURED',
          'Admin panel is not configured on this server.',
          503,
        );
      }
      const db = getDb();
      if (!db) {
        throw new AppError(
          'DATABASE_NOT_CONFIGURED',
          'Database is not configured',
          503,
        );
      }

      const payload = readAdminToken(request, config, 'session');
      const user = await new AdminRepository(db).findUserById(payload.sub);
      if (!user || !user.isActive || user.tokenVersion !== payload.tv) {
        throw new AppError('UNAUTHORIZED', 'Session is no longer valid.', 401);
      }

      const principal = toPrincipal(user, payload.auth);
      request.admin = principal;

      if (principal.mustChangePassword && !options.allowPasswordChange) {
        throw new AppError(
          'PASSWORD_CHANGE_REQUIRED',
          'You must change your password before continuing.',
          403,
        );
      }

      for (const permission of options.permissions ?? []) {
        if (!principal.permissions.has(permission)) {
          throw new AppError(
            'FORBIDDEN',
            'You do not have permission to do this.',
            403,
          );
        }
      }
    };
}
