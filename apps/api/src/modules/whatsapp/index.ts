import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { WhatsAppRepository } from './whatsapp.repository';
import { createWhatsAppWebhookRoutes } from './whatsapp.routes';

export { startWhatsAppWorker, stopWhatsAppWorker } from './whatsapp.worker';

/** Returns null when the feature is off, so nothing is mounted. */
export function createWhatsAppModule(
  config: AppConfig,
): FastifyPluginAsync | null {
  if (config.whatsappAssistantMode === 'off') return null;
  const db = getDb();
  if (!db) return null;
  return createWhatsAppWebhookRoutes({
    config,
    store: new WhatsAppRepository(db),
  });
}
