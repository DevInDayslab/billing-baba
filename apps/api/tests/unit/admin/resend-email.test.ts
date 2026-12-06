import { describe, expect, it } from 'bun:test';
import { sendWithResend } from '../../../src/providers/email/resend-email';

const message = {
  to: 'a@example.test',
  subject: 'S',
  html: '<p>H</p>',
  text: 'H',
};

describe('sendWithResend', () => {
  it('posts to Resend with the key and returns the id', async () => {
    let seen: { url: string; init: RequestInit } | null = null;
    const fake = (async (url: string, init: RequestInit) => {
      seen = { url, init };
      return new Response(JSON.stringify({ id: 'em_1' }), { status: 200 });
    }) as unknown as typeof fetch;
    const res = await sendWithResend(
      're_key',
      'BB <no-reply@x.test>',
      message,
      fake,
    );
    expect(res).toEqual({ ok: true, id: 'em_1' });
    expect(seen!.url).toBe('https://api.resend.com/emails');
    expect((seen!.init.headers as Record<string, string>).authorization).toBe(
      'Bearer re_key',
    );
    const body = JSON.parse(String(seen!.init.body));
    expect(body.to).toEqual(['a@example.test']);
    expect(body.from).toBe('BB <no-reply@x.test>');
  });

  it('reports an API error', async () => {
    const fake = (async () =>
      new Response(JSON.stringify({ message: 'domain not verified' }), {
        status: 403,
      })) as unknown as typeof fetch;
    expect(await sendWithResend('k', 'f', message, fake)).toEqual({
      ok: false,
      error: 'domain not verified',
    });
  });

  it('reports a network failure', async () => {
    const fake = (async () => {
      throw new Error('offline');
    }) as unknown as typeof fetch;
    expect(await sendWithResend('k', 'f', message, fake)).toEqual({
      ok: false,
      error: 'offline',
    });
  });
});
