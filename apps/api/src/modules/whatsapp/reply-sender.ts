import type { AppConfig } from '../../config/app_config';
import { createNotificationProvider } from '../../providers/notification/create-notification-provider';
import type { NotificationProvider } from '../../providers/notification/notification-provider';
import { type TemplateReply, templateFor } from './templates';
import {
  sendContentTemplate,
  TemplateDirectory,
  type TwilioCreds,
} from './twilio-api';
import type { WhatsAppStore } from './whatsapp.repository';

/** Sends one WhatsApp message and records it. Throws when the send fails (so the job retries). */
export type ReplySender = ((to: string, body: string) => Promise<void>) & {
  /** Shows a prepared action with Confirm / Edit / Cancel buttons (plain text if the template is missing). */
  confirm?: (to: string, preview: string) => Promise<void>;
};

const MAX_REPLY_CHARS = 1500;

export function createReplySender(
  config: AppConfig,
  store: Pick<WhatsAppStore, 'recordOutbound'>,
  options?: {
    /** Test hooks. */
    directory?: Pick<TemplateDirectory, 'sidFor'>;
    sendTemplate?: typeof sendContentTemplate;
    provider?: NotificationProvider;
  },
): ReplySender {
  const provider = options?.provider ?? createNotificationProvider(config);
  const creds: TwilioCreds | null =
    config.notificationProvider === 'twilio' &&
    config.twilioAccountSid &&
    config.twilioAuthToken
      ? {
          accountSid: config.twilioAccountSid,
          authToken: config.twilioAuthToken,
        }
      : null;
  const directory =
    options?.directory ?? (creds ? new TemplateDirectory(creds) : null);
  const sendTemplate = options?.sendTemplate ?? sendContentTemplate;

  async function tryTemplate(
    to: string,
    tpl: TemplateReply,
  ): Promise<string | null> {
    if (!creds || !directory || !config.twilioPhoneNumber) return null;
    const contentSid = await directory.sidFor(tpl.name);
    if (!contentSid) return null;
    return sendTemplate(creds, {
      from: config.twilioPhoneNumber,
      to,
      contentSid,
      variables: tpl.variables,
    });
  }

  const send = async (to: string, rawBody: string) => {
    const body = rawBody.slice(0, MAX_REPLY_CHARS);

    // Buttons when a template exists; otherwise (or if it fails) plain text.
    const tpl = templateFor(rawBody);
    if (tpl) {
      const sid = await tryTemplate(to, tpl);
      if (sid) {
        await store.recordOutbound({
          providerMessageId: sid,
          phoneE164: to,
          body,
        });
        return;
      }
    }

    const result = await provider.sendText({
      to,
      body,
      waitForDelivery: false,
    });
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

  const sender = send as ReplySender;
  sender.confirm = async (to, preview) => {
    const tpl: TemplateReply = {
      name: 'bb_confirm',
      variables: { '1': preview },
    };
    const sid = await tryTemplate(to, tpl);
    if (sid) {
      await store.recordOutbound({
        providerMessageId: sid,
        phoneE164: to,
        body: preview,
      });
      return;
    }
    await send(
      to,
      `${preview}\n\nReply 1 to confirm, 2 to change something, or 3 to cancel.`,
    );
  };
  return sender;
}
