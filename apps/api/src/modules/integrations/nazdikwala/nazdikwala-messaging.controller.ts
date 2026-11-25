import type { FastifyReply, FastifyRequest } from 'fastify';
import type { z } from 'zod';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { sendData } from '../../../shared/http/response';
import { requireAuthContext } from '../../inventory/inventory.controller-helpers';
import {
  chatConversationParamsSchema,
  chatImageParamsSchema,
  chatMessageBodySchema,
} from './nazdikwala-integration.schemas';
import { NazdikwalaMessagingService } from './nazdikwala-messaging.service';

function parse<T extends z.ZodType>(schema: T, value: unknown): z.infer<T> {
  const parsed = schema.safeParse(value);
  if (!parsed.success) {
    throw new AppError('VALIDATION_ERROR', 'Invalid request', 400);
  }
  return parsed.data;
}

export function createNazdikwalaMessagingController(config: AppConfig) {
  const service = () => new NazdikwalaMessagingService(config);
  const businessOf = (request: FastifyRequest) =>
    requireAuthContext(request).businessId;
  const conversationOf = (request: FastifyRequest) =>
    parse(chatConversationParamsSchema, request.params).conversationId;

  return {
    listConversations: async (request: FastifyRequest, reply: FastifyReply) =>
      sendData(reply, await service().listConversations(businessOf(request))),

    getThread: async (request: FastifyRequest, reply: FastifyReply) =>
      sendData(
        reply,
        await service().getThread(businessOf(request), conversationOf(request)),
      ),

    sendMessage: async (request: FastifyRequest, reply: FastifyReply) =>
      sendData(
        reply,
        await service().sendMessage(
          businessOf(request),
          conversationOf(request),
          parse(chatMessageBodySchema, request.body),
        ),
      ),

    markRead: async (request: FastifyRequest, reply: FastifyReply) =>
      sendData(
        reply,
        await service().markRead(businessOf(request), conversationOf(request)),
      ),

    getMessageImage: async (request: FastifyRequest, reply: FastifyReply) => {
      const params = parse(chatImageParamsSchema, request.params);
      return sendData(
        reply,
        await service().getMessageImage(
          businessOf(request),
          params.conversationId,
          params.assetId,
        ),
      );
    },

    listNotifications: async (request: FastifyRequest, reply: FastifyReply) =>
      sendData(reply, await service().listNotifications(businessOf(request))),
  };
}
