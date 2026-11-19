import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { PartyReminderScheduleService } from '../parties/party-reminder-schedule.service';

const FIFTEEN_MIN_MS = 15 * 60 * 1000;

let schedulerInterval: NodeJS.Timeout | null = null;
let startupTimeout: NodeJS.Timeout | null = null;

export function startAutomatedReminderScheduler(
  app: FastifyInstance,
  config: AppConfig,
): void {
  if (schedulerInterval || startupTimeout) {
    return;
  }

  let service: PartyReminderScheduleService | null = null;
  try {
    service = PartyReminderScheduleService.fromConfig(config);
  } catch {
    app.log.warn(
      'Automated reminder scheduler disabled — database not configured',
    );
    return;
  }

  const run = async () => {
    try {
      const count = await service!.processDueReminders(new Date());
      if (count > 0) {
        app.log.info({ count }, 'Party payment reminder job completed');
      }
    } catch (error) {
      app.log.error(error, 'Party payment reminder job failed');
    }
  };

  startupTimeout = setTimeout(() => {
    void run();
  }, 15_000);

  schedulerInterval = setInterval(() => {
    void run();
  }, FIFTEEN_MIN_MS);

  app.log.info('Automated party reminder scheduler started');
}

export function stopAutomatedReminderScheduler(): void {
  if (startupTimeout) {
    clearTimeout(startupTimeout);
    startupTimeout = null;
  }
  if (schedulerInterval) {
    clearInterval(schedulerInterval);
    schedulerInterval = null;
  }
}