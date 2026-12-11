import type { FastifyInstance } from 'fastify';
import { RecycleBinLifecycleService } from './recycle-bin-lifecycle.service';

const SIX_HOURS_MS = 6 * 60 * 60 * 1000;

let schedulerInterval: NodeJS.Timeout | null = null;

/**
 * Permanently removes recycle bin items past their retention window, for every
 * business. Runs shortly after startup and then every few hours.
 */
export function startRecycleBinScheduler(app: FastifyInstance): void {
  if (schedulerInterval) return;

  let running = false;
  const run = async () => {
    if (running) return;
    running = true;
    try {
      const count = await new RecycleBinLifecycleService().purgeExpired();
      if (count > 0) {
        app.log.info({ count }, 'Recycle bin retention purge completed');
      }
    } catch (error) {
      app.log.error({ err: error }, 'Recycle bin retention purge failed');
    } finally {
      running = false;
    }
  };

  setTimeout(() => void run(), 45_000);
  schedulerInterval = setInterval(() => void run(), SIX_HOURS_MS);
  app.log.info('Recycle bin scheduler started');
}
