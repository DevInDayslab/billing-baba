import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { resolveStorageProvider } from '../../providers/storage';
import { DbDriveStore } from './drive.repository';
import { DriveLibraryService } from './drive-library.service';

const SIX_HOURS_MS = 6 * 60 * 60 * 1000;

let schedulerInterval: NodeJS.Timeout | null = null;

/** Removes for good what has sat in Drive's Trash for DRIVE_TRASH_DAYS. */
export function startDriveTrashScheduler(
  app: FastifyInstance,
  config: AppConfig,
): void {
  if (schedulerInterval) return;
  const db = getDb();
  const provider = resolveStorageProvider(config);
  if (!db || !provider) return;
  const library = new DriveLibraryService(new DbDriveStore(db), provider);

  let running = false;
  const run = async () => {
    if (running) return;
    running = true;
    try {
      const count = await library.purgeExpired();
      if (count > 0) app.log.info({ count }, 'Drive trash purge completed');
    } catch (error) {
      app.log.error({ err: error }, 'Drive trash purge failed');
    } finally {
      running = false;
    }
  };

  setTimeout(() => void run(), 60_000);
  schedulerInterval = setInterval(() => void run(), SIX_HOURS_MS);
  app.log.info('Drive trash scheduler started');
}
