import { Readable } from 'node:stream';
import type { FastifyPluginAsync, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { authenticate } from '../../middleware/auth.middleware';
import { createAppleController } from './apple/apple.controller';
import { createSubscriptionController } from './subscription.controller';

type RequestWithRawBody = FastifyRequest & { rawBody?: Buffer };

export const createSubscriptionRoutes = (
  config: AppConfig,
): FastifyPluginAsync => {
  const controller = createSubscriptionController(config);
  const apple = createAppleController(config);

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
      // Fastify needs a stream back from preParsing; a bare Buffer crashes the parser.
      return Readable.from([rawBody]);
    });

    app.post('/webhook', controller.webhook);
    // Apple App Store Server Notifications V2 (public; authenticity = signed JWS).
    app.post('/apple/notifications', apple.notifications);

    app.get('/plans', controller.getPlans);

    const authOnly = [authenticate];
    app.get(
      '/account/current',
      { preHandler: authOnly },
      controller.getCurrent,
    );
    app.get(
      '/account/entitlements',
      { preHandler: authOnly },
      controller.getAccountEntitlements,
    );
    app.get('/current', { preHandler: authOnly }, controller.getCurrent);
    app.get('/history', { preHandler: authOnly }, controller.getHistory);
    app.post('/create-order', { preHandler: authOnly }, controller.createOrder);
    app.post(
      '/coupons/validate',
      { preHandler: authOnly },
      controller.validateCoupon,
    );
    app.post('/verify', { preHandler: authOnly }, controller.verify);
    app.post('/refresh', { preHandler: authOnly }, controller.refresh);
    app.post('/cancel', { preHandler: authOnly }, controller.cancel);
    app.post('/apple/verify', { preHandler: authOnly }, apple.verify);
    app.post('/apple/restore', { preHandler: authOnly }, apple.restore);
    app.get('/apple/eligibility', { preHandler: authOnly }, apple.eligibility);
  };
};
