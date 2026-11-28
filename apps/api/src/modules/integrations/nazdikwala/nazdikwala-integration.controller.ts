import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { sendData } from '../../../shared/http/response';
import {
  linkAuthorizeBodySchema,
  linkCompleteBodySchema,
  linkInitiateBodySchema,
  linkPreviewBodySchema,
  integrationSettingsPatchSchema,
  mutateIdempotencyBodySchema,
  reconnectBodySchema,
  catalogImportBodySchema,
  catalogImportCandidatesQuerySchema,
  onlineOrderActionBodySchema,
  onlineOrderParamsSchema,
} from './nazdikwala-integration.schemas';
import { NazdikwalaIntegrationService } from './nazdikwala-integration.service';
import {
  enrichNazdikwalaCatalogItemImages,
  listNazdikwalaCatalogItems,
} from './nazdikwala-catalog.service';
import { listItemAvailabilityForBusiness } from './nazdikwala-item-availability';
import { NazdikwalaOnlineOrderService } from './nazdikwala-online-order.service';
import type { IntegrationRawBodyRequest } from '../shared/integration-request.types';
import { requireAuthContext } from '../../inventory/inventory.controller-helpers';

function onlineOrderIdOf(request: FastifyRequest): string {
  const parsed = onlineOrderParamsSchema.safeParse(request.params);
  if (!parsed.success) {
    throw new AppError('VALIDATION_ERROR', 'Invalid online order id', 400);
  }
  return parsed.data.onlineOrderId;
}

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
        nazdikwalaVendorDisplayName: parsed.data.nazdikwala_vendor_display_name,
        nazdikwalaPublicShopId: parsed.data.nazdikwala_public_shop_id,
        nazdikwalaVendorCity: parsed.data.nazdikwala_vendor_city,
        nazdikwalaVendorState: parsed.data.nazdikwala_vendor_state,
        nazdikwalaVendorImageUrl: parsed.data.nazdikwala_vendor_image_url,
        nazdikwalaVendorVerified: parsed.data.nazdikwala_vendor_verified,
        nazdikwalaBusinessType: parsed.data.nazdikwala_business_type,
        nazdikwalaPartnerSecret: parsed.data.nazdikwala_partner_secret,
        correlationId: request.id,
      });
      return reply.status(200).send(result);
    },

    status: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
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
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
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
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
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
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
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
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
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
        throw new AppError(
          'VALIDATION_ERROR',
          'nazdikwala_vendor_id required',
          400,
        );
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
        throw new AppError(
          'VALIDATION_ERROR',
          'nazdikwala_vendor_id required',
          400,
        );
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
        throw new AppError(
          'VALIDATION_ERROR',
          'nazdikwala_vendor_id required',
          400,
        );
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
        throw new AppError(
          'VALIDATION_ERROR',
          'nazdikwala_vendor_id required',
          400,
        );
      }
      const result = await service.platformDisconnectByVendor(vendorId);
      return sendData(reply, result);
    },

    rotatePlatformSecret: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
      }
      const result = await service.rotateInboundPlatformSecret({
        businessId,
        accountId: request.accountId!,
      });
      return sendData(reply, result.data);
    },

    listAvailability: async (request: FastifyRequest, reply: FastifyReply) => {
      const raw = request as IntegrationRawBodyRequest;
      const businessId = raw.integrationBusinessId;
      if (!businessId) {
        throw new AppError(
          'INTEGRATION_NOT_FOUND',
          'Integration not found',
          404,
        );
      }
      const query = request.query as {
        limit?: string;
        cursor?: string;
        billing_baba_item_ids?: string;
      };
      const limit = Number(query.limit ?? '100');
      const itemIds = query.billing_baba_item_ids
        ? query.billing_baba_item_ids
            .split(',')
            .map((id) => id.trim())
            .filter(Boolean)
        : undefined;
      const result = await listItemAvailabilityForBusiness(businessId, {
        limit,
        cursor: query.cursor ?? null,
        itemIds,
      });
      return reply.status(200).send({
        schema_version: 1,
        ...result,
      });
    },

    patchSettings: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
      }
      const parsed = integrationSettingsPatchSchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.patchIntegrationSettings({
        businessId,
        defaultMarketplacePricingSource:
          parsed.data.default_marketplace_pricing_source,
        orderPopupsEnabled: parsed.data.order_popups_enabled,
        idempotencyKey: parsed.data.idempotency_key,
      });
      return sendData(reply, result);
    },

    listCatalogImportCandidates: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
      }
      const parsed = catalogImportCandidatesQuerySchema.safeParse(
        request.query,
      );
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid query', 400);
      }
      const result = await service.listCatalogImportCandidates({
        businessId,
        cursor: parsed.data.cursor,
        limit: parsed.data.limit,
      });
      return sendData(reply, result.data);
    },

    importCatalogProducts: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
      }
      const parsed = catalogImportBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const result = await service.importCatalogProducts({
        businessId,
        idempotencyKey: parsed.data.idempotency_key,
        items: parsed.data.items,
      });
      return sendData(reply, result.data);
    },

    listCatalogItems: async (request: FastifyRequest, reply: FastifyReply) => {
      const raw = request as IntegrationRawBodyRequest;
      const businessId = raw.integrationBusinessId;
      if (!businessId) {
        throw new AppError(
          'INTEGRATION_NOT_FOUND',
          'Integration not found',
          404,
        );
      }
      const query = request.query as {
        limit?: string;
        cursor?: string;
        updated_since?: string;
      };
      const limit = Number(query.limit ?? '100');
      const result = await listNazdikwalaCatalogItems({
        businessId,
        limit,
        cursor: query.cursor ?? null,
        updatedSince: query.updated_since ?? null,
      });
      result.data = await enrichNazdikwalaCatalogItemImages(
        config,
        businessId,
        result.data,
      );
      return reply.status(200).send(result);
    },

    listOnlineOrders: async (request: FastifyRequest, reply: FastifyReply) => {
      const businessId = request.businessId;
      if (!businessId) {
        throw new AppError(
          'BUSINESS_NOT_SELECTED',
          'Business not selected',
          400,
        );
      }
      const query = request.query as { status?: string; refresh?: string };
      const orders = new NazdikwalaOnlineOrderService(config);
      const result = await orders.list(businessId, query.status, {
        refresh: query.refresh === 'true',
      });
      return sendData(reply, result);
    },

    getOnlineOrder: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId } = requireAuthContext(request);
      const orders = new NazdikwalaOnlineOrderService(config);
      const result = await orders.get(businessId, onlineOrderIdOf(request));
      return sendData(reply, result);
    },

    runOnlineOrderAction: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const { businessId } = requireAuthContext(request);
      const parsed = onlineOrderActionBodySchema.safeParse(request.body);
      if (!parsed.success) {
        throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400);
      }
      const orders = new NazdikwalaOnlineOrderService(config);
      const result = await orders.runAction(
        businessId,
        onlineOrderIdOf(request),
        parsed.data,
      );
      return sendData(reply, result);
    },

    getOnlineOrderPaymentScreenshot: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const { businessId } = requireAuthContext(request);
      const orders = new NazdikwalaOnlineOrderService(config);
      const result = await orders.paymentScreenshot(
        businessId,
        onlineOrderIdOf(request),
      );
      return sendData(reply, result);
    },

    listDeliveryContacts: async (
      request: FastifyRequest,
      reply: FastifyReply,
    ) => {
      const { businessId } = requireAuthContext(request);
      const orders = new NazdikwalaOnlineOrderService(config);
      return sendData(reply, await orders.deliveryContacts(businessId));
    },

    patchOnlineOrder: async (request: FastifyRequest, reply: FastifyReply) => {
      const { businessId, accountId, userId } = requireAuthContext(request);
      const params = request.params as { onlineOrderId?: string };
      const body = request.body as {
        status?: 'accepted' | 'rejected';
        finalize?: boolean;
        to_status?: 'PACKING' | 'OUT_FOR_DELIVERY' | 'DELIVERED';
        assign_platform_delivery?: boolean;
      };
      const orders = new NazdikwalaOnlineOrderService(config);
      const result = await orders.patch(
        businessId,
        accountId,
        userId,
        params.onlineOrderId!,
        {
          status: body.status,
          finalize: body.finalize === true,
          to_status: body.to_status,
          assign_platform_delivery: body.assign_platform_delivery === true,
        },
      );
      return sendData(reply, result);
    },
  };
}
