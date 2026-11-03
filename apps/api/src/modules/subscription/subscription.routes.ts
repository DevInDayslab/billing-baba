import type { FastifyPluginAsync, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { authenticate } from '../../middleware/auth.middleware';
import {
  createSubscriptionController,
} from './subscription.controller';

type RequestWithRawBody = FastifyRequest & { rawBody?: Buffer };

export const createSubscriptionRoutes = (
  config: AppConfig,
): FastifyPluginAsync => {
  const controller = createSubscriptionController(config);

  return async (app) => {
    app.addHook('preParsing', async (request, _reply, payload) => {
      if (!request.url.includes('/webhook')) {
        return payload;
      }

      const chunks: Buffer[] = [];
      for await (const chunk of payload) {
        chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
      }
      const rawBody = Buffer.concat(chunks);
      (request as RequestWithRawBody).rawBody = rawBody;
      return rawBody;
    });

    app.post('/webhook', controller.webhook);

    app.get('/plans', controller.getPlans);

    const authOnly = [authenticate];
    app.get('/account/current', { preHandler: authOnly }, controller.getCurrent);
    app.get('/account/entitlements', { preHandler: authOnly }, controller.getAccountEntitlements);
    app.get('/current', { preHandler: authOnly }, controller.getCurrent);
    app.get('/history', { preHandler: authOnly }, controller.getHistory);
    app.post('/create-order', { preHandler: authOnly }, controller.createOrder);
    app.post('/verify', { preHandler: authOnly }, controller.verify);
    app.post('/refresh', { preHandler: authOnly }, controller.refresh);
    app.post('/cancel', { preHandler: authOnly }, controller.cancel);
  };
};
