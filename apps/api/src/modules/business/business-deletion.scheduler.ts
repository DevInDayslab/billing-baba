import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { BusinessService } from './business.service';

const HOUR_MS = 60 * 60 * 1000;

let schedulerInterval: NodeJS.Timeout | null = null;

/**
 * Erases companies whose 30-day deletion grace period has ended, whether or not
 * anyone signs in again. Runs shortly after startup and then hourly.
 */
export function startBusinessDeletionScheduler(
  app: FastifyInstance,
  config: AppConfig,
): void {
  if (schedulerInterval) {
    return;
  }

  const service = new BusinessService(config);
  let running = false;

  const run = async () => {
    if (running) return;
    running = true;
    try {
      const count = await service.purgeDueDeletions(app.log);
      if (count > 0) {
        app.log.info({ count }, 'Company deletion job completed');
      }
    } catch (error) {
      app.log.error({ err: error }, 'Company deletion job failed');
    } finally {
      running = false;
    }
  };

  setTimeout(() => {
    void run();
  }, 15_000);

  schedulerInterval = setInterval(() => {
    void run();
  }, HOUR_MS);

  app.log.info('Company deletion scheduler started');
}
