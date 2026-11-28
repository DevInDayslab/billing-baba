import { Readable } from 'node:stream';
import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import { authenticate } from '../../../middleware/auth.middleware';
import { requireBusiness } from '../../../middleware/require-business.middleware';
import type { IntegrationRawBodyRequest } from '../shared/integration-request.types';
import { captureIntegrationRawBody } from '../shared/integration-raw-body';
import { createPartnerHmacPreHandler } from '../shared/partner-hmac.middleware';
import { createPlatformHmacPreHandler } from '../shared/platform-hmac.middleware';
import { requireOwnerOrManager } from '../shared/require-owner-or-manager.middleware';
import { createNazdikwalaIntegrationController } from './nazdikwala-integration.controller';
import { createNazdikwalaMessagingController } from './nazdikwala-messaging.controller';

const captureRawBodyPaths = [
  '/nazdikwala/link/preview',
  '/nazdikwala/link/authorize',
  '/nazdikwala/link/complete',
  '/nazdikwala/partner/ping',
  '/nazdikwala/platform/linked-business-display',
  '/nazdikwala/platform/refresh-vendor-display',
  '/nazdikwala/platform/disconnect',
  '/nazdikwala/platform/link-state',
  '/nazdikwala/catalog/items',
  '/nazdikwala/availability',
];

export const createNazdikwalaIntegrationRoutes = (
  config: AppConfig,
): FastifyPluginAsync => {
  const controller = createNazdikwalaIntegrationController(config);
  const chats = createNazdikwalaMessagingController(config);
  const platformHmac = createPlatformHmacPreHandler(config);
  const partnerHmac = createPartnerHmacPreHandler(config);

  return async (app) => {
    app.addHook('preParsing', async (request, _reply, payload) => {
      const path = request.url.split('?')[0] ?? '';
      const shouldCapture = captureRawBodyPaths.some((segment) =>
        path.endsWith(segment),
      );
      if (!shouldCapture) {
        return payload;
      }

      const rawBody = await captureIntegrationRawBody(payload);
      (request as IntegrationRawBodyRequest).rawBody = rawBody;
      return Readable.from([rawBody]);
    });

    const userAuth = [authenticate, requireBusiness, requireOwnerOrManager];
    const userRead = [authenticate, requireBusiness];

    app.post(
      '/nazdikwala/link/initiate',
      { preHandler: userAuth },
      controller.initiate,
    );
    app.post(
      '/nazdikwala/link/preview',
      { preHandler: [platformHmac] },
      controller.preview,
    );
    app.post(
      '/nazdikwala/link/authorize',
      { preHandler: [platformHmac] },
      controller.authorize,
    );
    app.post(
      '/nazdikwala/link/complete',
      { preHandler: [platformHmac] },
      controller.complete,
    );
    app.get('/nazdikwala/status', { preHandler: userRead }, controller.status);
    app.post('/nazdikwala/resync', { preHandler: userAuth }, controller.resync);
    app.get(
      '/nazdikwala/catalog/import-candidates',
      { preHandler: userRead },
      controller.listCatalogImportCandidates,
    );
    app.post(
      '/nazdikwala/catalog/import',
      { preHandler: userAuth },
      controller.importCatalogProducts,
    );
    app.post(
      '/nazdikwala/disconnect',
      { preHandler: userAuth },
      controller.disconnect,
    );
    app.post(
      '/nazdikwala/credentials/rotate',
      { preHandler: userAuth },
      controller.rotate,
    );
    app.post(
      '/nazdikwala/platform-secret/rotate',
      { preHandler: userAuth },
      controller.rotatePlatformSecret,
    );
    app.post(
      '/nazdikwala/reconnect',
      { preHandler: userAuth },
      controller.reconnect,
    );
    app.post(
      '/nazdikwala/partner/ping',
      { preHandler: [partnerHmac] },
      controller.partnerPing,
    );
    app.post(
      '/nazdikwala/platform/linked-business-display',
      { preHandler: [platformHmac] },
      controller.platformLinkedBusinessDisplay,
    );
    app.post(
      '/nazdikwala/platform/refresh-vendor-display',
      { preHandler: [platformHmac] },
      controller.platformRefreshVendorDisplay,
    );
    app.post(
      '/nazdikwala/platform/disconnect',
      { preHandler: [platformHmac] },
      controller.platformDisconnectByVendor,
    );
    app.post(
      '/nazdikwala/platform/link-state',
      { preHandler: [platformHmac] },
      controller.platformLinkStateForVendor,
    );
    app.get(
      '/nazdikwala/catalog/items',
      { preHandler: [partnerHmac] },
      controller.listCatalogItems,
    );
    app.get(
      '/nazdikwala/availability',
      { preHandler: [partnerHmac] },
      controller.listAvailability,
    );
    app.patch(
      '/nazdikwala/settings',
      { preHandler: userAuth },
      controller.patchSettings,
    );
    app.get(
      '/nazdikwala/online-orders',
      { preHandler: userRead },
      controller.listOnlineOrders,
    );
    app.get(
      '/nazdikwala/online-orders/:onlineOrderId',
      { preHandler: userRead },
      controller.getOnlineOrder,
    );
    app.post(
      '/nazdikwala/online-orders/:onlineOrderId/actions',
      { preHandler: userAuth },
      controller.runOnlineOrderAction,
    );
    app.get(
      '/nazdikwala/online-orders/:onlineOrderId/payment-screenshot',
      { preHandler: userAuth },
      controller.getOnlineOrderPaymentScreenshot,
    );
    app.get(
      '/nazdikwala/delivery-contacts',
      { preHandler: userAuth },
      controller.listDeliveryContacts,
    );
    app.get(
      '/nazdikwala/messages/conversations',
      { preHandler: userRead },
      chats.listConversations,
    );
    app.get(
      '/nazdikwala/messages/conversations/:conversationId',
      { preHandler: userRead },
      chats.getThread,
    );
    app.post(
      '/nazdikwala/messages/conversations/:conversationId/messages',
      // Room for an image sent as base64.
      { preHandler: userAuth, bodyLimit: 8 * 1024 * 1024 },
      chats.sendMessage,
    );
    app.post(
      '/nazdikwala/messages/conversations/:conversationId/read',
      { preHandler: userAuth },
      chats.markRead,
    );
    app.get(
      '/nazdikwala/messages/conversations/:conversationId/media/:assetId',
      { preHandler: userRead },
      chats.getMessageImage,
    );
    app.get(
      '/nazdikwala/notifications',
      { preHandler: userRead },
      chats.listNotifications,
    );
    app.patch(
      '/nazdikwala/online-orders/:onlineOrderId',
      { preHandler: userAuth },
      controller.patchOnlineOrder,
    );
  };
};
