import type { FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';
import { ReferralService } from './referral.service';

const codeBody = z.object({ code: z.string().trim().min(3).max(24) });

function service() {
  const db = getDb();
  if (!db) {
    throw new AppError(
      'DATABASE_NOT_CONFIGURED',
      'Database is not configured',
      503,
    );
  }
  return new ReferralService(db);
}

function accountId(request: FastifyRequest): string {
  if (!request.accountId) {
    throw new AppError('UNAUTHORIZED', 'Account not found in token', 401);
  }
  return request.accountId;
}

function parseCode(value: unknown): string {
  const parsed = codeBody.safeParse(value);
  if (!parsed.success) {
    throw new AppError('VALIDATION_ERROR', 'Enter a referral code.', 400);
  }
  return parsed.data.code;
}

export const referralController = {
  me: async (request: FastifyRequest, reply: FastifyReply) =>
    sendData(reply, await service().overview(accountId(request))),

  preview: async (request: FastifyRequest, reply: FastifyReply) =>
    sendData(reply, await service().preview(parseCode(request.query))),

  apply: async (request: FastifyRequest, reply: FastifyReply) =>
    sendData(
      reply,
      await service().apply(accountId(request), parseCode(request.body)),
    ),
};
