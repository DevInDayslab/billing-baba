import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { authenticate } from '../../middleware/auth.middleware';
import { createBusinessBrandingController } from '../business/business-branding.controller';
import { createAuthController } from './auth.controller';

export function createAuthRoutes(config: AppConfig): FastifyPluginAsync {
  const controller = createAuthController(config);
  const brandingController = createBusinessBrandingController(config);

  return async (app) => {
    app.post('/login', controller.login);
    app.post('/login-with-device-trust', controller.loginWithDeviceTrust);
    app.post('/refresh', controller.refresh);
    app.post('/logout', { preHandler: authenticate }, controller.logout);
    app.get('/me', { preHandler: authenticate }, controller.me);
    // Account deletion: OTP-verified, carried out after a cooling-off period.
    app.delete('/me', { preHandler: authenticate }, controller.deleteAccount);
    app.post(
      '/me/deletion',
      { preHandler: authenticate },
      controller.deleteAccount,
    );
    app.get(
      '/me/deletion',
      { preHandler: authenticate },
      controller.accountDeletionStatus,
    );
    app.post(
      '/me/cancel-deletion',
      { preHandler: authenticate },
      controller.cancelAccountDeletion,
    );
    app.patch(
      '/me/contact',
      { preHandler: authenticate },
      controller.updateAccountContact,
    );
    app.post(
      '/me/avatar',
      { preHandler: authenticate },
      brandingController.uploadAvatar,
    );
    app.delete(
      '/me/avatar',
      { preHandler: authenticate },
      brandingController.deleteAvatar,
    );

    if (config.reviewLoginPhone && config.reviewLoginOtp) {
      app.post('/review-login', controller.reviewLogin);
      app.post('/review-login/check', controller.reviewLoginCheck);
    }

    if (config.enableDevLogin) {
      app.post('/dev-login', controller.devLogin);
    }
  };
}
