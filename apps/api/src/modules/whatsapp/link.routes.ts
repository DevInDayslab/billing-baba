import type { FastifyPluginAsync } from 'fastify';
import { z } from 'zod';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { authenticate } from '../../middleware/auth.middleware';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';
import { maskPhoneE164 } from '../../shared/utils/phone-number';
import { MAX_LINKED_NUMBERS } from './identity';
import { IdentityRepository } from './identity.repository';
import { LinkService } from './link';

const idParams = z.object({ id: z.uuid() });

/**
 * App-side management of the WhatsApp numbers that can use the assistant
 * (mounted at /api/v1/whatsapp). The owner creates a code here and sends it
 * from the extra number as "LINK 12345678".
 */
export function createWhatsAppLinkRoutes(
  config: AppConfig,
): FastifyPluginAsync {
  return async (app) => {
    const db = getDb();
    if (!db) return;
    const repo = new IdentityRepository(db);
    const links = new LinkService(repo, repo);
    const preHandler = [authenticate];

    function requireOwner(request: {
      accountId?: string;
      role?: string;
    }): string {
      if (!request.accountId)
        throw new AppError('UNAUTHORIZED', 'Account not found in token', 401);
      if (request.role !== 'owner') {
        throw new AppError(
          'FORBIDDEN',
          'Only the business owner can manage WhatsApp numbers',
          403,
        );
      }
      return request.accountId;
    }

    app.get('/numbers', { preHandler }, async (request, reply) => {
      const accountId = requireOwner(request);
      const numbers = await repo.listIdentities(accountId);
      return sendData(reply, {
        max: MAX_LINKED_NUMBERS,
        sender_number: config.twilioPhoneNumber ?? null,
        numbers: numbers.map((n) => ({
          id: n.id,
          phone_masked: maskPhoneE164(n.phoneE164),
          linked_at: n.linkedAt.toISOString(),
        })),
      });
    });

    app.post('/link-code', { preHandler }, async (request, reply) => {
      const accountId = requireOwner(request);
      const result = await links.createCode(accountId);
      if (result.kind === 'limit_reached') {
        throw new AppError(
          'WHATSAPP_NUMBER_LIMIT',
          `You can link at most ${result.max} WhatsApp numbers. Remove one first.`,
          409,
        );
      }
      return sendData(reply, {
        code: result.code,
        expires_at: result.expiresAt.toISOString(),
        linked: result.linked,
        max: result.max,
        sender_number: config.twilioPhoneNumber ?? null,
        instructions: `From the WhatsApp number you want to link, send this message to ${config.twilioPhoneNumber ?? 'the Billing Baba number'}: LINK ${result.code}`,
      });
    });

    app.delete('/numbers/:id', { preHandler }, async (request, reply) => {
      const accountId = requireOwner(request);
      const { id } = idParams.parse(request.params);
      const removed = await repo.revokeIdentityById(accountId, id);
      if (!removed) throw new AppError('NOT_FOUND', 'Number not found', 404);
      return sendData(reply, { removed: true });
    });
  };
}
