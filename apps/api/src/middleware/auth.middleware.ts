import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { JwtAccessPayload } from '../modules/auth/auth.types';
import { AppError } from '../shared/errors/app-error';
import { loadAccountAccessState } from './account-existence';

export const ACCOUNT_DELETION_PENDING = 'ACCOUNT_DELETION_PENDING';

/**
 * Routes a session may still use while its account waits to be deleted: read
 * the pending date, cancel it, or sign out. Matched on the route's path.
 */
const ROUTES_OPEN_DURING_DELETION = [
  '/auth/me/deletion',
  '/auth/me/cancel-deletion',
  '/auth/logout',
];

export async function authenticate(
  request: FastifyRequest,
  _reply: FastifyReply,
): Promise<void> {
  try {
    await request.jwtVerify<JwtAccessPayload>();
  } catch {
    throw new AppError('UNAUTHORIZED', 'Invalid or expired access token', 401);
  }

  const payload = request.user as JwtAccessPayload;
  // The token may outlive its account (deleted from another device).
  const { deletionRequestedAt } = await loadAccountAccessState(
    payload.account_id,
  );
  if (deletionRequestedAt) {
    enforceDeletionLock(request, payload, deletionRequestedAt);
  }
  request.accountId = payload.account_id;
  request.phone = payload.phone;
  request.userId = payload.user_id;
  request.businessId = payload.business_id;
  request.role = payload.role;
}

/**
 * True when [payload] comes from a sign-in made after the deletion was
 * requested. Every session that existed at the request was revoked, so such a
 * session can only come from a new OTP sign-in.
 */
export function isSignedInAfterDeletionRequest(
  payload: JwtAccessPayload,
  deletionRequestedAt: Date,
): boolean {
  return (
    payload.issued_at_ms != null &&
    payload.issued_at_ms >= deletionRequestedAt.getTime()
  );
}

/**
 * An account waiting to be deleted cannot be used. Sessions from before the
 * request are signed out (401). A new sign-in may only decide: keep the
 * deletion (sign out) or cancel it; everything else is refused (403).
 */
function enforceDeletionLock(
  request: FastifyRequest,
  payload: JwtAccessPayload,
  deletionRequestedAt: Date,
): void {
  const route = request.routeOptions?.url ?? '';
  // Signing out is always allowed (its refresh token is already revoked).
  if (route.endsWith('/auth/logout')) return;
  if (!isSignedInAfterDeletionRequest(payload, deletionRequestedAt)) {
    throw new AppError(
      ACCOUNT_DELETION_PENDING,
      'This account is scheduled for deletion. Sign in again to cancel it.',
      401,
    );
  }
  if (ROUTES_OPEN_DURING_DELETION.some((path) => route.endsWith(path))) {
    return;
  }
  throw new AppError(
    ACCOUNT_DELETION_PENDING,
    'This account is scheduled for deletion. Cancel the deletion to keep using it.',
    403,
  );
}

export async function registerAuthMiddleware(
  _app: FastifyInstance,
): Promise<void> {
  // Route-level authentication uses the `authenticate` preHandler.
}
