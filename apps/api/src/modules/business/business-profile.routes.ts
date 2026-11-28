import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { createRequireOwnerRole } from '../../middleware/require-licensed-account.middleware';
import { createBusinessController } from './business.controller';

export const createBusinessProfileRoutes = (
  config: AppConfig,
): FastifyPluginAsync => {
  const controller = createBusinessController(config);
  const requireOwner = createRequireOwnerRole();
  const withBusiness = [authenticate, requireBusiness];
  const ownerBusiness = [authenticate, requireBusiness, requireOwner];

  return async (app) => {
    app.get('/profile', { preHandler: withBusiness }, controller.getProfile);
    app.put(
      '/profile',
      { preHandler: ownerBusiness },
      controller.updateProfile,
    );
    app.get(
      '/commerce-settings',
      { preHandler: withBusiness },
      controller.getCommerceSettings,
    );
    app.patch(
      '/commerce-settings',
      { preHandler: ownerBusiness },
      controller.updateCommerceSettings,
    );
  };
};
