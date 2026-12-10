import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { AccountDeletionService } from './account-deletion.service';

const HOUR_MS = 60 * 60 * 1000;

let schedulerInterval: NodeJS.Timeout | null = null;

/**
 * Erases accounts whose deletion cooling-off period has ended, whether or not
 * anyone signs in again. Runs shortly after startup and then hourly.
 */
export function startAccountDeletionScheduler(
  app: FastifyInstance,
  config: AppConfig,
): void {
  if (schedulerInterval) {
    return;
  }

  const service = new AccountDeletionService(config);
  let running = false;

  const run = async () => {
    if (running) return;
    running = true;
    try {
      const count = await service.purgeDueDeletions(app.log);
      if (count > 0) {
        app.log.info({ count }, 'Account deletion job completed');
      }
    } catch (error) {
      app.log.error({ err: error }, 'Account deletion job failed');
    } finally {
      running = false;
    }
  };

  setTimeout(() => {
    void run();
  }, 20_000);

  schedulerInterval = setInterval(() => {
    void run();
  }, HOUR_MS);

  app.log.info('Account deletion scheduler started');
}
