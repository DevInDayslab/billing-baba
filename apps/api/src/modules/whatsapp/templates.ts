import { MESSAGES } from './onboarding/service';

export type TemplateReply = {
  name: string;
  variables?: Record<string, string>;
};

/**
 * Decides which saved Twilio template (with tap buttons) should be sent instead
 * of a plain-text message. The text is always the fallback, so a missing or
 * broken template never blocks the conversation.
 */
export function templateFor(text: string): TemplateReply | null {
  if (text === MESSAGES.welcome) return { name: 'bb_welcome' };
  if (text === MESSAGES.askType) return { name: 'bb_business_type' };
  if (text === MESSAGES.askGst) return { name: 'bb_has_gst' };
  if (text.startsWith('Please check your details:')) {
    const details = text
      .replace(/^Please check your details:\s*/, '')
      .replace(/\s*Reply 1 to confirm[\s\S]*$/, '')
      .trim();
    return { name: 'bb_confirm', variables: { '1': details } };
  }
  return null;
}
