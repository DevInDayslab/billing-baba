import { describe, expect, test } from 'bun:test';
import { createDocumentSender } from '../../../src/modules/whatsapp/document-sender';
import { sendMediaMessage } from '../../../src/modules/whatsapp/twilio-api';

const config = {
  twilioAccountSid: 'ACtest',
  twilioAuthToken: 'tok',
  twilioPhoneNumber: '+919584558455',
} as never;
const doc = {
  businessId: 'b',
  accountId: 'a',
  id: 'd1',
  type: 'tax_invoice',
  number: 'INV-1',
  caption: 'INV-1 - Sharma',
};

describe('createDocumentSender', () => {
  test('resolves the app’s PDF link and sends it as media with a caption', async () => {
    const calls: { to: string; mediaUrl: string; body?: string }[] = [];
    const send = createDocumentSender(config, {
      resolvePdf: async () => ({
        download_url: 'https://files.example/INV-1.pdf',
        file_name: 'INV-1.pdf',
      }),
      sendMedia: (async (
        _c: unknown,
        i: { to: string; mediaUrl: string; body?: string },
      ) => {
        calls.push(i);
        return 'SM1';
      }) as never,
    });
    expect(await send('+919811111111', doc)).toBe(true);
    expect(calls).toEqual([
      {
        from: '+919584558455',
        to: '+919811111111',
        mediaUrl: 'https://files.example/INV-1.pdf',
        body: 'INV-1 - Sharma',
      } as never,
    ]);
  });

  test('false (never throws) when the PDF cannot be built or Twilio refuses', async () => {
    const broken = createDocumentSender(config, {
      resolvePdf: async () => {
        throw new Error('render failed');
      },
    });
    expect(await broken('+919811111111', doc)).toBe(false);
    const refused = createDocumentSender(config, {
      resolvePdf: async () => ({ download_url: 'u', file_name: 'f' }),
      sendMedia: (async () => null) as never,
    });
    expect(await refused('+919811111111', doc)).toBe(false);
  });

  test('false when Twilio is not configured', async () => {
    const none = createDocumentSender({} as never, {
      resolvePdf: async () => ({ download_url: 'u', file_name: 'f' }),
    });
    expect(await none('+919811111111', doc)).toBe(false);
  });
});

describe('sendMediaMessage', () => {
  test('posts MediaUrl and Body with whatsapp: addresses', async () => {
    let body = '';
    const sid = await sendMediaMessage(
      { accountSid: 'ACt', authToken: 't' },
      {
        from: '+919584558455',
        to: '+919811111111',
        mediaUrl: 'https://x/y.pdf',
        body: 'cap',
      },
      (async (_u: string, init: RequestInit) => {
        body = String(init.body);
        return new Response(JSON.stringify({ sid: 'SMz' }), { status: 201 });
      }) as never,
    );
    expect(sid).toBe('SMz');
    const p = new URLSearchParams(body);
    expect(p.get('From')).toBe('whatsapp:+919584558455');
    expect(p.get('To')).toBe('whatsapp:+919811111111');
    expect(p.get('MediaUrl')).toBe('https://x/y.pdf');
    expect(p.get('Body')).toBe('cap');
  });
  test('null on failure', async () => {
    expect(
      await sendMediaMessage(
        { accountSid: 'a', authToken: 't' },
        { from: 'f', to: 't', mediaUrl: 'u' },
        (async () => new Response('x', { status: 400 })) as never,
      ),
    ).toBeNull();
  });
});
