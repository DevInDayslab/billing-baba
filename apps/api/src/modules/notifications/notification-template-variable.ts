import type { NotificationSendError } from '../../providers/notification';

/** Twilio WhatsApp codes that mean freeform is blocked — retry with Content template. */
const WHATSAPP_FREEFORM_BLOCKED_PROVIDER_CODES = new Set(['21654', '63016']);

export function isWhatsappFreeformBlockedError(
  error?: NotificationSendError,
): boolean {
  if (!error) return false;
  if (error.code === 'SESSION_WINDOW') return true;
  const providerCode = error.providerCode?.trim();
  return (
    providerCode != null &&
    WHATSAPP_FREEFORM_BLOCKED_PROVIDER_CODES.has(providerCode)
  );
}

/** Single-line template variables: no newlines/tabs, collapsed spaces, bounded length. */
export function sanitizeNotificationTemplateVariable(
  text: string,
  maxLength = 900,
): string {
  const collapsed = text
    .replace(/[\r\n\t]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (collapsed.length <= maxLength) return collapsed;
  if (maxLength <= 3) return collapsed.slice(0, maxLength);
  return `${collapsed.slice(0, maxLength - 3)}...`;
}