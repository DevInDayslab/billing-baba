import type { FastifyPluginAsync } from 'fastify';
import { authenticate } from '../../middleware/auth.middleware';
import { referralController } from './referral.controller';

export const referralRoutes: FastifyPluginAsync = async (app) => {
  const authOnly = { preHandler: [authenticate] };
  app.get('/me', authOnly, referralController.me);
  app.get('/preview', authOnly, referralController.preview);
  app.post('/apply', authOnly, referralController.apply);
};
