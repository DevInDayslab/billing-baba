import { Readable } from 'node:stream';
import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import type { IntegrationRawBodyRequest } from '../shared/integration-request.types';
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

      let rawBody: Buffer;
      if (Buffer.isBuffer(payload)) {
        rawBody = payload;
      } else if (typeof payload === 'string') {
        rawBody = Buffer.from(payload);
      } else {
        const chunks: Buffer[] = [];
        for await (const chunk of payload as AsyncIterable<Buffer>) {
          chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
        }
        rawBody = Buffer.concat(chunks);
      }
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