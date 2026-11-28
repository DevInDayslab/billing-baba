import type { FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import type { AppConfig } from '../../../config/app_config';
import { getDb } from '../../../db/client';
import { AppError } from '../../../shared/errors/app-error';
import { sendData } from '../../../shared/http/response';
import { AppleSubscriptionService } from './apple.service';
import { AppleSignedDataVerifier, type AppleVerifier } from './apple-verifier';

const verifyBody = z.object({ signedTransaction: z.string().min(20) });
const restoreBody = z.object({
  signedTransactions: z.array(z.string().min(20)).max(50),
});
const notificationBody = z.object({ signedPayload: z.string().min(20) });

function requireAccountId(request: FastifyRequest): string {
  if (!request.accountId) {
    throw new AppError('UNAUTHORIZED', 'Account not found in token', 401);
  }
  return request.accountId;
}

function parse<T>(schema: z.ZodType<T>, body: unknown): T {
  const result = schema.safeParse(body);
  if (!result.success) {
    throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
  }
  return result.data;
}

/** Builds the service lazily; Apple billing is disabled until configured. */
export function createAppleServiceFactory(
  config: AppConfig,
  verifierOverride?: AppleVerifier,
) {
  let verifier: AppleVerifier | null = verifierOverride ?? null;
  return (request: FastifyRequest): AppleSubscriptionService => {
    if (!config.apple) {
      throw new AppError(
        'APPLE_NOT_CONFIGURED',
        'Apple subscriptions are not available',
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
    verifier ??= new AppleSignedDataVerifier(config.apple);
    return new AppleSubscriptionService({
      db,
      config: config.apple,
      verifier,
      logger: request.log,
    });
  };
}

export function createAppleController(
  config: AppConfig,
  verifierOverride?: AppleVerifier,
) {
  const serviceFor = createAppleServiceFactory(config, verifierOverride);

  return {
    verify: async (request: FastifyRequest, reply: FastifyReply) => {
      const accountId = requireAccountId(request);
      const body = parse(verifyBody, request.body);
      const data = await serviceFor(request).verifyTransaction(
        accountId,
        body.signedTransaction,
      );
      return sendData(reply, data);
    },

    restore: async (request: FastifyRequest, reply: FastifyReply) => {
      const accountId = requireAccountId(request);
      const body = parse(restoreBody, request.body);
      const data = await serviceFor(request).restore(
        accountId,
        body.signedTransactions,
      );
      return sendData(reply, data);
    },

    eligibility: async (request: FastifyRequest, reply: FastifyReply) => {
      const accountId = requireAccountId(request);
      const data = await serviceFor(request).eligibility(accountId);
      return sendData(reply, data);
    },

    /**
     * App Store Server Notifications V2. Always 200 once recorded; verification
     * failures return 400 so spoofed calls are rejected, processing failures
     * return 500 so Apple retries.
     */
    notifications: async (request: FastifyRequest, reply: FastifyReply) => {
      const body = parse(notificationBody, request.body);
      const result = await serviceFor(request).handleNotification(
        body.signedPayload,
      );
      return sendData(reply, result);
    },
  };
}
