import { Readable } from 'node:stream';
import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import type { IntegrationRawBodyRequest } from '../shared/integration-request.types';
import { captureIntegrationRawBody } from '../shared/integration-raw-body';
import { createPartnerHmacPreHandler } from '../shared/partner-hmac.middleware';
import { NazdikwalaWebhookService } from '../nazdikwala/nazdikwala-webhook.service';

const captureRawBodyPaths = ['/orders', '/movement'];

export const createNazdikwalaWebhooksRoutes = (
  config: AppConfig,
): FastifyPluginAsync => {
  const partnerHmac = createPartnerHmacPreHandler(config);
  const service = new NazdikwalaWebhookService(config);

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

    app.post(
      '/orders',
      { preHandler: [partnerHmac] },
      async (request, reply) => {
        const raw = request as IntegrationRawBodyRequest;
        const body = JSON.parse(raw.rawBody?.toString('utf8') ?? '{}');
        const result = await service.handleOrderWebhook(
          raw.integrationId!,
          raw.integrationBusinessId!,
          body,
        );
        return reply.status(result.duplicate ? 200 : 202).send(result);
      },
    );

    app.post(
      '/movement',
      { preHandler: [partnerHmac] },
      async (request, reply) => {
        const raw = request as IntegrationRawBodyRequest;
        const body = JSON.parse(raw.rawBody?.toString('utf8') ?? '{}');
        const result = await service.handleMovementWebhook(
          raw.integrationId!,
          raw.integrationBusinessId!,
          body,
        );
        return reply.status(202).send(result);
      },
    );
  };
};
