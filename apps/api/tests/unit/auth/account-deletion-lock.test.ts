import { afterEach, describe, expect, test } from 'bun:test';
import type { FastifyReply, FastifyRequest } from 'fastify';
import {
  rememberAccountDeletionState,
  resetKnownAccounts,
} from '../../../src/middleware/account-existence';
import { authenticate } from '../../../src/middleware/auth.middleware';
import type { JwtAccessPayload } from '../../../src/modules/auth/auth.types';
import { AppError } from '../../../src/shared/errors/app-error';

const ACCOUNT = '11111111-2222-4333-8444-555555555555';
const REQUESTED_AT = new Date('2026-12-10T10:00:00.000Z');

function request(route: string, issuedAtMs?: number): FastifyRequest {
  const payload: JwtAccessPayload = {
    account_id: ACCOUNT,
    phone: '919876543210',
    ...(issuedAtMs != null ? { issued_at_ms: issuedAtMs } : {}),
  };
  const req = {
    routeOptions: { url: `/api/v1${route}` },
    user: undefined as unknown,
    async jwtVerify() {
      req.user = payload;
      return payload;
    },
  };
  return req as unknown as FastifyRequest;
}

async function errorCode(
  req: FastifyRequest,
): Promise<{ code: string; status: number } | null> {
  try {
    await authenticate(req, {} as FastifyReply);
    return null;
  } catch (error) {
    if (!(error instanceof AppError)) throw error;
    return { code: error.code, status: error.statusCode };
  }
}

describe('account waiting to be deleted', () => {
  afterEach(() => resetKnownAccounts());

  test('sessions from before the request are signed out', async () => {
    rememberAccountDeletionState(ACCOUNT, REQUESTED_AT);
    const before = REQUESTED_AT.getTime() - 1;

    expect(await errorCode(request('/parties', before))).toEqual({
      code: 'ACCOUNT_DELETION_PENDING',
      status: 401,
    });
    // Even the deletion endpoints: an old session cannot cancel.
    expect(
      await errorCode(request('/auth/me/cancel-deletion', before)),
    ).toEqual({ code: 'ACCOUNT_DELETION_PENDING', status: 401 });
    // Signing out still works.
    expect(await errorCode(request('/auth/logout', before))).toBeNull();
    // Tokens from servers without issued_at_ms count as old.
    expect((await errorCode(request('/parties')))?.status).toBe(401);
  });

  test('a new sign-in may only cancel the deletion or sign out', async () => {
    rememberAccountDeletionState(ACCOUNT, REQUESTED_AT);
    const after = REQUESTED_AT.getTime() + 1;

    expect(await errorCode(request('/parties', after))).toEqual({
      code: 'ACCOUNT_DELETION_PENDING',
      status: 403,
    });
    expect(await errorCode(request('/auth/me', after))).not.toBeNull();
    expect(await errorCode(request('/auth/me/deletion', after))).toBeNull();
    expect(
      await errorCode(request('/auth/me/cancel-deletion', after)),
    ).toBeNull();
    expect(await errorCode(request('/auth/logout', after))).toBeNull();
  });

  test('once cancelled, the account works again', async () => {
    rememberAccountDeletionState(ACCOUNT, REQUESTED_AT);
    rememberAccountDeletionState(ACCOUNT, null);

    expect(
      await errorCode(request('/parties', REQUESTED_AT.getTime() - 1)),
    ).toBeNull();
  });
});
