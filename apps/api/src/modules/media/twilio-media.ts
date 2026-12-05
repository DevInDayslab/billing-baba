import type { TwilioCreds } from '../whatsapp/twilio-api';

export const MAX_MEDIA_BYTES = 16 * 1024 * 1024;

export type DownloadedMedia = { bytes: Uint8Array; contentType: string };

export type MediaFetchResult =
  | { ok: true; media: DownloadedMedia }
  | { ok: false; reason: 'too_large' | 'unavailable' };

/** Only Twilio's own hosts get our credentials (never a redirect target we did not expect). */
const TWILIO_HOST = /(^|\.)twilio\.com$/i;

/**
 * Downloads one inbound attachment. Twilio media URLs need basic auth and
 * redirect to a CDN; the credentials are sent only to twilio.com hosts and the
 * redirect is followed without them. Reads at most `maxBytes`.
 */
export async function downloadTwilioMedia(
  creds: TwilioCreds,
  url: string,
  options: { maxBytes?: number; fetchImpl?: typeof fetch } = {},
): Promise<MediaFetchResult> {
  const maxBytes = options.maxBytes ?? MAX_MEDIA_BYTES;
  const fetchImpl = options.fetchImpl ?? fetch;
  const auth = `Basic ${Buffer.from(`${creds.accountSid}:${creds.authToken}`).toString('base64')}`;
  try {
    let target = new URL(url);
    if (target.protocol !== 'https:')
      return { ok: false, reason: 'unavailable' };
    for (let hop = 0; hop < 4; hop++) {
      const headers: Record<string, string> = TWILIO_HOST.test(target.hostname)
        ? { authorization: auth }
        : {};
      const res = await fetchImpl(target, {
        headers,
        redirect: 'manual',
        signal: AbortSignal.timeout(30_000),
      });
      if (res.status >= 300 && res.status < 400) {
        const location = res.headers.get('location');
        if (!location) return { ok: false, reason: 'unavailable' };
        target = new URL(location, target);
        if (target.protocol !== 'https:')
          return { ok: false, reason: 'unavailable' };
        continue;
      }
      if (!res.ok || !res.body) return { ok: false, reason: 'unavailable' };
      const declared = Number(res.headers.get('content-length') ?? 0);
      if (declared > maxBytes) return { ok: false, reason: 'too_large' };

      const chunks: Uint8Array[] = [];
      let total = 0;
      const reader = res.body.getReader();
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        total += value.byteLength;
        if (total > maxBytes) {
          await reader.cancel().catch(() => {});
          return { ok: false, reason: 'too_large' };
        }
        chunks.push(value);
      }
      const bytes = new Uint8Array(total);
      let offset = 0;
      for (const c of chunks) {
        bytes.set(c, offset);
        offset += c.byteLength;
      }
      return {
        ok: true,
        media: {
          bytes,
          contentType:
            res.headers.get('content-type') ?? 'application/octet-stream',
        },
      };
    }
    return { ok: false, reason: 'unavailable' };
  } catch {
    return { ok: false, reason: 'unavailable' };
  }
}

/** "audio/ogg; codecs=opus" → "audio/ogg". */
export function baseMime(contentType: string): string {
  return (contentType.split(';')[0] ?? '').trim().toLowerCase();
}
