import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { createAdminRoutes } from './admin.routes';

export const createAdminModule =
  (config: AppConfig): FastifyPluginAsync =>
  async (app) => {
    await app.register(createAdminRoutes(config));
  };
