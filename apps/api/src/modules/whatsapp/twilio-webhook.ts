import twilio from 'twilio';

/**
 * Twilio signs `POST` webhooks with HMAC-SHA1 over (full URL + sorted form params)
 * using the account auth token. The URL must be exactly what Twilio was configured to call.
 */
export function buildWebhookUrl(
  publicApiUrl: string,
  requestUrl: string,
): string {
  return `${publicApiUrl.replace(/\/+$/, '')}${requestUrl}`;
}

export function isValidTwilioSignature(input: {
  authToken: string;
  signature: string | undefined;
  url: string;
  params: Record<string, string>;
}): boolean {
  if (!input.signature) return false;
  try {
    return twilio.validateRequest(
      input.authToken,
      input.signature,
      input.url,
      input.params,
    );
  } catch {
    return false;
  }
}

/** Test helper / local tooling: compute the signature Twilio would send. */
export function signTwilioRequest(
  authToken: string,
  url: string,
  params: Record<string, string>,
): string {
  return twilio.getExpectedTwilioSignature(authToken, url, params);
}

const E164 = /^\+[1-9]\d{7,14}$/;

/** `whatsapp:+919876543210` → `+919876543210` (null if not a valid E.164 number). */
export function parseWhatsAppAddress(value: string | undefined): string | null {
  if (!value) return null;
  const raw = value.trim().replace(/^whatsapp:/i, '');
  return E164.test(raw) ? raw : null;
}

export type InboundWhatsAppMessage = {
  messageSid: string;
  phoneE164: string;
  body: string | null;
  numMedia: number;
  media: { url: string; content_type: string }[];
  /** Quick-reply button the user tapped, when applicable. */
  buttonPayload: string | null;
};

/** Returns null when the payload is not a usable inbound message. */
export function parseInboundMessage(
  params: Record<string, string>,
): InboundWhatsAppMessage | null {
  const messageSid = params.MessageSid?.trim();
  const phoneE164 = parseWhatsAppAddress(params.From);
  if (!messageSid || !phoneE164) return null;

  const numMedia = Math.max(
    0,
    Number.parseInt(params.NumMedia ?? '0', 10) || 0,
  );
  const media: InboundWhatsAppMessage['media'] = [];
  for (let i = 0; i < Math.min(numMedia, 10); i++) {
    const url = params[`MediaUrl${i}`];
    if (url) {
      media.push({
        url,
        content_type:
          params[`MediaContentType${i}`] ?? 'application/octet-stream',
      });
    }
  }

  return {
    messageSid,
    phoneE164,
    body: params.Body?.length ? params.Body : null,
    numMedia,
    media,
    buttonPayload:
      params.ButtonPayload?.trim() || params.ListId?.trim() || null,
  };
}

export type StatusCallback = {
  messageSid: string;
  status: string;
  errorCode: string | null;
};

export function parseStatusCallback(
  params: Record<string, string>,
): StatusCallback | null {
  const messageSid = params.MessageSid?.trim() || params.SmsSid?.trim();
  const status = (params.MessageStatus ?? params.SmsStatus)?.trim();
  if (!messageSid || !status) return null;
  return { messageSid, status, errorCode: params.ErrorCode?.trim() || null };
}

/**
 * What a button or list tap means to the typed conversation. Buttons send a
 * fixed id (set in the Twilio template); the conversation already understands
 * these words, so taps and typing behave identically.
 */
const BUTTON_TEXT: Record<string, string> = {
  register: 'register',
  existing: 'existing',
  learn_more: 'learn more',
  gst_yes: '1',
  gst_no: '2',
  confirm: '1',
  edit: '2',
  cancel: 'cancel',
  cancel_setup: 'cancel',
  skip: 'skip',
  yes: 'yes',
  no: 'no',
  paid: '1',
  resend_link: '2',
  change_plan: '3',
  create_anyway: 'create anyway',
  retail: 'retail',
  wholesale: 'wholesale',
  distributor: 'distributor',
  manufacturer: 'manufacturer',
  services: 'services',
  restaurant: 'restaurant',
  other: 'other',
};

export function buttonToText(payload: string | null): string | null {
  if (!payload) return null;
  return BUTTON_TEXT[payload.toLowerCase()] ?? null;
}
