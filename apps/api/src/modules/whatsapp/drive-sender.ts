import type { AppConfig } from '../../config/app_config';
import { namedFileLink } from './file-names';
import { sendMediaMessage, type TwilioCreds } from './twilio-api';

/** Sends a Drive file (by short-lived signed link) as a WhatsApp attachment. */
export type DriveFileSender = (
  phoneE164: string,
  file: { url: string; caption: string; fileName?: string },
) => Promise<boolean>;

export function createDriveFileSender(
  config: AppConfig,
  sendMedia: typeof sendMediaMessage = sendMediaMessage,
): DriveFileSender {
  const creds: TwilioCreds | null =
    config.twilioAccountSid && config.twilioAuthToken
      ? {
          accountSid: config.twilioAccountSid,
          authToken: config.twilioAuthToken,
        }
      : null;
  return async (phoneE164, file) => {
    if (!creds || !config.twilioPhoneNumber) return false;
    const sid = await sendMedia(creds, {
      from: config.twilioPhoneNumber,
      to: phoneE164,
      mediaUrl: file.fileName
        ? await namedFileLink(config, file.url, file.fileName)
        : file.url,
      body: file.caption,
    });
    return sid !== null;
  };
}
