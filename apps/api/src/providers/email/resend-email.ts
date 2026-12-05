/** Minimal Resend client (https://resend.com/docs/api-reference/emails/send-email). */
export type EmailMessage = {
  to: string;
  subject: string;
  html: string;
  text: string;
};

export async function sendWithResend(
  apiKey: string,
  from: string,
  message: EmailMessage,
  fetchImpl: typeof fetch = fetch,
): Promise<{ ok: true; id: string } | { ok: false; error: string }> {
  try {
    const res = await fetchImpl('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        authorization: `Bearer ${apiKey}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({ from, ...message, to: [message.to] }),
      signal: AbortSignal.timeout(10_000),
    });
    const body = (await res.json().catch(() => ({}))) as {
      id?: string;
      message?: string;
    };
    if (!res.ok)
      return { ok: false, error: body.message ?? `HTTP ${res.status}` };
    return { ok: true, id: body.id ?? '' };
  } catch (error) {
    return { ok: false, error: (error as Error).message };
  }
}
