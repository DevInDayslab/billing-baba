import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { AppError } from '../../shared/errors/app-error';
import { partyIdParamSchema } from '../invoice-share/invoice-share.utils';
import { PartyReminderScheduleService } from './party-reminder-schedule.service';
import { upsertPartyReminderScheduleBodySchema } from './party-reminder-schedule.schema';

function requireAuthContext(request: FastifyRequest): {
  accountId: string;
  businessId: string;
} {
  const accountId = request.accountId;
  const businessId = request.businessId;
  if (!accountId || !businessId) {
    throw new AppError('UNAUTHORIZED', 'Authentication required', 401);
  }
  return { accountId, businessId };
}

export function createPartyReminderScheduleController(config: AppConfig) {
  const service = PartyReminderScheduleService.fromConfig(config);

  return {
    list: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId } = requireAuthContext(request);
      const data = await service.list(businessId);
      return reply.send({ data });
    },

    get: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId } = requireAuthContext(request);
      const { id: partyId } = partyIdParamSchema.parse(request.params);
      const data = await service.get(businessId, partyId);
      return reply.send({ data });
    },

    upsert: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId, accountId } = requireAuthContext(request);
      const { id: partyId } = partyIdParamSchema.parse(request.params);
      const body = upsertPartyReminderScheduleBodySchema.parse(
        request.body ?? {},
      );
      const data = await service.upsert(businessId, partyId, accountId, body);
      return reply.send({ data });
    },

    delete: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId } = requireAuthContext(request);
      const { id: partyId } = partyIdParamSchema.parse(request.params);
      await service.delete(businessId, partyId);
      return reply.send({ data: { deleted: true } });
    },
  };
}