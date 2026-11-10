import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { sendData } from '../../../shared/http/response';
import {
  linkAuthorizeBodySchema,
  linkCompleteBodySchema,
  linkInitiateBodySchema,
  linkPreviewBodySchema,
  mutateIdempotencyBodySchema,
  reconnectBodySchema,
} from './nazdikwala-integration.schemas';
import { NazdikwalaIntegrationService } from './nazdikwala-integration.service';

export function createNazdikwalaIntegrationController(config: AppConfig) {
  const service = new NazdikwalaIntegrationService(config);

  return {
    initiate: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = linkInitiateBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.linkInitiate({
        businessId: parsed.data.business_id,
        accountId: request.accountId!,
        idempotencyKey: parsed.data.idempotency_key,
        jwtBusinessId: request.businessId,
      });
      return sendData(reply, result.data);
    },

    preview: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = linkPreviewBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.linkPreview({
        linkChallengeId: parsed.data.link_challenge_id,
        challengeCode: parsed.data.challenge_code,
        clientIp: request.ip,
        correlationId: request.id,
      });
      return reply.status(200).send(result);
    },

    authorize: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = linkAuthorizeBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.linkAuthorize({
        linkChallengeId: parsed.data.link_challenge_id,
        challengeCode: parsed.data.challenge_code,
        nazdikwalaVendorId: parsed.data.nazdikwala_vendor_id,
        idempotencyKey: parsed.data.idempotency_key,
        clientIp: request.ip,
        correlationId: request.id,
      });
      return reply.status(200).send(result);
    },

    complete: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = linkCompleteBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.linkComplete({
        authorizationCode: parsed.data.authorization_code,
        nazdikwalaVendorId: parsed.data.nazdikwala_vendor_id,
        integrationId: parsed.data.integration_id,
        idempotencyKey: parsed.data.idempotency_key,
        nazdikwalaVendorDisplayName:
          parsed.data.nazdikwala_vendor_display_name,
        nazdikwalaPublicShopId: parsed.data.nazdikwala_public_shop_id,
        nazdikwalaVendorCity: parsed.data.nazdikwala_vendor_city,
        nazdikwalaVendorState: parsed.data.nazdikwala_vendor_state,
        nazdikwalaVendorImageUrl: parsed.data.nazdikwala_vendor_image_url,
        nazdikwalaVendorVerified: parsed.data.nazdikwala_vendor_verified,
        nazdikwalaBusinessType: parsed.data.nazdikwala_business_type,
        correlationId: request.id,
      });
      return reply.status(200).send(result);
    },

    status: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.getStatus(businessId);
      return sendData(reply, result.data);
    },

    resync: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = mutateIdempotencyBodySchema.safeParse(request.body ?? {});
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.resyncVendorDisplay({
        businessId,
        accountId: request.accountId!,
        idempotencyKey: parsed.data.idempotency_key,
      });
      return sendData(reply, result.data);
    },

    disconnect: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.disconnect({
        businessId,
        accountId: request.accountId!,
      });
      return sendData(reply, result.data);
    },

    rotate: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = mutateIdempotencyBodySchema.safeParse(request.body ?? {});
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.rotateCredentials({
        businessId,
        accountId: request.accountId!,
        idempotencyKey: parsed.data.idempotency_key,
      });
      return sendData(reply, result.data);
    },

    reconnect: async (request: FastifyRequest, reply: FastifyReply) => {
      const parsed = reconnectBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.reconnect({
        businessId,
        accountId: request.accountId!,
        nazdikwalaVendorId: parsed.data.nazdikwala_vendor_id,
        idempotencyKey: parsed.data.idempotency_key,
      });
      return sendData(reply, result.data);
    },

    partnerPing: async (_request: FastifyRequest, reply: FastifyReply) => {
      const result = await service.partnerPing();
      return sendData(reply, result.data);
    },

    platformLinkedBusinessDisplay: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const body = request.body as { nazdikwala_vendor_id?: string };
      const vendorId = body?.nazdikwala_vendor_id?.trim();
      if (!vendorId) {
        throw new AppError('VALIDATION_ERROR', 'nazdikwala_vendor_id required', 400);
      }
      const result = await service.linkedBusinessDisplayForVendor(vendorId);
      return sendData(reply, result);
    },

    platformRefreshVendorDisplay: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const body = request.body as { nazdikwala_vendor_id?: string };
      const vendorId = body?.nazdikwala_vendor_id?.trim();
      if (!vendorId) {
        throw new AppError('VALIDATION_ERROR', 'nazdikwala_vendor_id required', 400);
      }
      const result = await service.platformResyncVendorDisplay(vendorId);
      return sendData(reply, result);
    },

    platformLinkStateForVendor: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const body = request.body as { nazdikwala_vendor_id?: string };
      const vendorId = body?.nazdikwala_vendor_id?.trim();
      if (!vendorId) {
        throw new AppError('VALIDATION_ERROR', 'nazdikwala_vendor_id required', 400);
      }
      const result = await service.platformLinkStateForVendor(vendorId);
      return sendData(reply, result);
    },

    platformDisconnectByVendor: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const body = request.body as { nazdikwala_vendor_id?: string };
      const vendorId = body?.nazdikwala_vendor_id?.trim();
      if (!vendorId) {
        throw new AppError('VALIDATION_ERROR', 'nazdikwala_vendor_id required', 400);
      }
      const result = await service.platformDisconnectByVendor(vendorId);
      return sendData(reply, result);
    },

    rotatePlatformSecret: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError('BUSINESS_NOT_SELECTED', 'Business not selected', 400);
      }
      const result = await service.rotateInboundPlatformSecret({
        businessId,
        accountId: request.accountId!,
      });
      return sendData(reply, result.data);
    },
  };
}
