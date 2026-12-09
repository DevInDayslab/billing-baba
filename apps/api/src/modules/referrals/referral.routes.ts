import type { FastifyPluginAsync } from 'fastify';
import { authenticate } from '../../middleware/auth.middleware';
import { referralController } from './referral.controller';

export const referralRoutes: FastifyPluginAsync = async (app) => {
  const authOnly = { preHandler: [authenticate] };
  app.get('/me', authOnly, referralController.me);
  app.get('/preview', authOnly, referralController.preview);
  // Public: the website's /r/:code page checks a shared code. Returns only { valid, code }.
  app.get('/check', referralController.preview);
  app.post('/apply', authOnly, referralController.apply);
};
