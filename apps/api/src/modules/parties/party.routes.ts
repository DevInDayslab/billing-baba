import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { createLoyaltyController } from '../loyalty/loyalty.controller';
import { createPartyController } from './party.controller';
import { createPartyProfileImageController } from './party-profile-image.controller';
import { createPartyReminderScheduleController } from './party-reminder-schedule.controller';

export const createPartyRoutes = (config: AppConfig): FastifyPluginAsync => {
  const controller = createPartyController(config);
  const profileImageController = createPartyProfileImageController(config);
  const loyaltyController = createLoyaltyController();
  const reminderScheduleController =
    createPartyReminderScheduleController(config);

  return async (app) => {
    const preHandler = [authenticate, requireBusiness];

    app.get('/reminder-schedules', { preHandler }, reminderScheduleController.list);

    app.get('/', { preHandler }, controller.list);
    app.post('/', { preHandler }, controller.create);
    app.get('/:id/delete-status', { preHandler }, controller.getDeleteStatus);
    app.get('/:id/ledger', { preHandler }, controller.getLedger);
    app.get('/:id/notes', { preHandler }, controller.getNotes);
    app.put('/:id/notes', { preHandler }, controller.upsertNotes);
    app.delete('/:id/notes', { preHandler }, controller.clearNotes);
    app.get('/:id/loyalty', { preHandler }, loyaltyController.getPartyBalance);
    app.get(
      '/:id/loyalty/transactions',
      { preHandler },
      loyaltyController.listPartyTransactions,
    );
    app.post(
      '/:id/profile-image',
      { preHandler },
      profileImageController.upload,
    );
    app.delete(
      '/:id/profile-image',
      { preHandler },
      profileImageController.delete,
    );
    app.put(
      '/:id/reminder-schedule',
      { preHandler },
      reminderScheduleController.upsert,
    );
    app.delete(
      '/:id/reminder-schedule',
      { preHandler },
      reminderScheduleController.delete,
    );
    app.get(
      '/:id/reminder-schedule',
      { preHandler },
      reminderScheduleController.get,
    );

    app.get('/:id', { preHandler }, controller.getById);
    app.patch('/:id', { preHandler }, controller.update);
    app.delete('/:id', { preHandler }, controller.delete);
  };
};
