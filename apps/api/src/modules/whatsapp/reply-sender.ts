import type { AppConfig } from '../../config/app_config';
import { createNotificationProvider } from '../../providers/notification/create-notification-provider';
import type { WhatsAppStore } from './whatsapp.repository';

/** Sends one WhatsApp text and records it. Throws when the send fails (so the job retries). */
export type ReplySender = (to: string, body: string) => Promise<void>;

const MAX_REPLY_CHARS = 1500;

export function createReplySender(
  config: AppConfig,
  store: Pick<WhatsAppStore, 'recordOutbound'>,
): ReplySender {
  const provider = createNotificationProvider(config);
  return async (to, rawBody) => {
    const body = rawBody.slice(0, MAX_REPLY_CHARS);
    const result = await provider.sendText({ to, body });
    if (!result.success) {
      throw new Error(`send failed: ${result.error?.code ?? 'UNKNOWN'}`);
    }
    if (result.providerMessageId) {
      await store.recordOutbound({
        providerMessageId: result.providerMessageId,
        phoneE164: to,
        body,
      });
    }
  };
}
