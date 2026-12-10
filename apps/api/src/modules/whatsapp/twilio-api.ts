/** Small Twilio REST helpers (typing indicator, templates). Everything here is best-effort. */

export type TwilioCreds = { accountSid: string; authToken: string };

const auth = (c: TwilioCreds) =>
  `Basic ${Buffer.from(`${c.accountSid}:${c.authToken}`).toString('base64')}`;

/** Marks the message read and shows "typing…" in WhatsApp for a few seconds. */
export async function sendTypingIndicator(
  creds: TwilioCreds,
  messageSid: string,
  fetchImpl: typeof fetch = fetch,
): Promise<boolean> {
  try {
    const res = await fetchImpl(
      'https://messaging.twilio.com/v2/Indicators/Typing.json',
      {
        method: 'POST',
        headers: {
          authorization: auth(creds),
          'content-type': 'application/x-www-form-urlencoded',
        },
        body: new URLSearchParams({
          messageId: messageSid,
          channel: 'whatsapp',
        }),
      },
    );
    return res.ok;
  } catch {
    return false;
  }
}

/** Looks up Content Template SIDs by name (cached), so no SIDs need to be configured. */
export class TemplateDirectory {
  private cache: { at: number; map: Map<string, string> } | null = null;

  constructor(
    private readonly creds: TwilioCreds,
    private readonly fetchImpl: typeof fetch = fetch,
    private readonly ttlMs = 10 * 60_000,
    private readonly now: () => number = Date.now,
  ) {}

  async sidFor(name: string): Promise<string | null> {
    const t = this.now();
    if (!this.cache || t - this.cache.at > this.ttlMs) {
      this.cache = { at: t, map: await this.load() };
    }
    return this.cache.map.get(name) ?? null;
  }

  private async load(): Promise<Map<string, string>> {
    const map = new Map<string, string>();
    try {
      const res = await this.fetchImpl(
        'https://content.twilio.com/v1/Content?PageSize=100',
        {
          headers: { authorization: auth(this.creds) },
        },
      );
      if (!res.ok) return map;
      const data = (await res.json()) as {
        contents?: { sid: string; friendly_name: string }[];
      };
      for (const c of data.contents ?? []) map.set(c.friendly_name, c.sid);
    } catch {
      /* fall back to plain text */
    }
    return map;
  }
}

/** Sends a saved template (buttons, list). Returns the message SID, or null on failure. */
export async function sendContentTemplate(
  creds: TwilioCreds,
  input: {
    from: string;
    to: string;
    contentSid: string;
    variables?: Record<string, string>;
  },
  fetchImpl: typeof fetch = fetch,
): Promise<string | null> {
  try {
    const form = new URLSearchParams({
      From: input.from.startsWith('whatsapp:')
        ? input.from
        : `whatsapp:${input.from}`,
      To: input.to.startsWith('whatsapp:') ? input.to : `whatsapp:${input.to}`,
      ContentSid: input.contentSid,
    });
    if (input.variables)
      form.set('ContentVariables', JSON.stringify(input.variables));
    const res = await fetchImpl(
      `https://api.twilio.com/2010-04-01/Accounts/${creds.accountSid}/Messages.json`,
      {
        method: 'POST',
        headers: {
          authorization: auth(creds),
          'content-type': 'application/x-www-form-urlencoded',
        },
        body: form,
      },
    );
    if (!res.ok) return null;
    const data = (await res.json()) as { sid?: string };
    return data.sid ?? null;
  } catch {
    return null;
  }
}

export type MessageOutcome = {
  state: 'sent' | 'failed' | 'pending';
  errorCode: number | null;
};

/**
 * Twilio accepts a message before WhatsApp delivers it, and reports some failures a moment later
 * (63016: outside the 24-hour window). Polls the message briefly to see which it was.
 * 'pending' means still queued after the polls; treat it as accepted.
 */
export async function awaitMessageOutcome(
  creds: TwilioCreds,
  messageSid: string,
  fetchImpl: typeof fetch = fetch,
  delaysMs: number[] = [800, 1500, 2000],
  sleep: (ms: number) => Promise<void> = (ms) =>
    new Promise((r) => setTimeout(r, ms)),
): Promise<MessageOutcome> {
  for (const delay of delaysMs) {
    await sleep(delay);
    try {
      const res = await fetchImpl(
        `https://api.twilio.com/2010-04-01/Accounts/${creds.accountSid}/Messages/${messageSid}.json`,
        { headers: { authorization: auth(creds) } },
      );
      if (!res.ok) continue;
      const data = (await res.json()) as {
        status?: string;
        error_code?: number | string | null;
      };
      const code =
        data.error_code == null || data.error_code === ''
          ? null
          : Number(data.error_code);
      if (data.status === 'failed' || data.status === 'undelivered')
        return { state: 'failed', errorCode: code };
      if (
        data.status === 'sent' ||
        data.status === 'delivered' ||
        data.status === 'read'
      )
        return { state: 'sent', errorCode: null };
    } catch {
      /* try again */
    }
  }
  return { state: 'pending', errorCode: null };
}

/** Sends a file (PDF, image) by public link with a caption. Returns the message SID, or null on failure. */
export async function sendMediaMessage(
  creds: TwilioCreds,
  input: { from: string; to: string; mediaUrl: string; body?: string },
  fetchImpl: typeof fetch = fetch,
): Promise<string | null> {
  try {
    const form = new URLSearchParams({
      From: input.from.startsWith('whatsapp:')
        ? input.from
        : `whatsapp:${input.from}`,
      To: input.to.startsWith('whatsapp:') ? input.to : `whatsapp:${input.to}`,
      MediaUrl: input.mediaUrl,
    });
    if (input.body) form.set('Body', input.body.slice(0, 1000));
    const res = await fetchImpl(
      `https://api.twilio.com/2010-04-01/Accounts/${creds.accountSid}/Messages.json`,
      {
        method: 'POST',
        headers: {
          authorization: auth(creds),
          'content-type': 'application/x-www-form-urlencoded',
        },
        body: form,
      },
    );
    if (!res.ok) return null;
    const data = (await res.json()) as { sid?: string };
    return data.sid ?? null;
  } catch {
    return null;
  }
}
