import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { createNazdikwalaIntegrationRoutes } from './nazdikwala/nazdikwala-integration.routes';

export const createIntegrationsModule =
  (config: AppConfig): FastifyPluginAsync =>
  async (app) => {
    await app.register(createNazdikwalaIntegrationRoutes(config));
  };
