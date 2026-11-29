import { describe, expect, test } from 'bun:test';
import Fastify from 'fastify';
import { registerErrorHandler } from '../../../src/middleware/error.middleware';
import { MESSAGES } from '../../../src/modules/whatsapp/onboarding/service';
import { createReplySender } from '../../../src/modules/whatsapp/reply-sender';
import { templateFor } from '../../../src/modules/whatsapp/templates';
import {
  sendContentTemplate,
  sendTypingIndicator,
  TemplateDirectory,
} from '../../../src/modules/whatsapp/twilio-api';
import {
  buttonToText,
  parseInboundMessage,
  signTwilioRequest,
} from '../../../src/modules/whatsapp/twilio-webhook';
import { createWhatsAppWebhookRoutes } from '../../../src/modules/whatsapp/whatsapp.routes';

const creds = { accountSid: 'ACtest', authToken: 'tok' };
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status });

describe('templateFor', () => {
  test('menus with buttons map to their templates', () => {
    expect(templateFor(MESSAGES.welcome)?.name).toBe('bb_welcome');
    expect(templateFor(MESSAGES.askType)?.name).toBe('bb_business_type');
    expect(templateFor(MESSAGES.askGst)?.name).toBe('bb_has_gst');
  });
  test('the summary becomes bb_confirm with only the details as the variable', () => {
    const t = templateFor(
      'Please check your details:\n\nName: Raj\nBusiness: Raj Store\n\nReply 1 to confirm, 2 to change something, or CANCEL.',
    );
    expect(t?.name).toBe('bb_confirm');
    expect(t?.variables?.['1']).toBe('Name: Raj\nBusiness: Raj Store');
  });
  test('ordinary text has no template', () => {
    expect(templateFor('What is your name?')).toBeNull();
  });
});

describe('button taps', () => {
  test('ids map to the typed answers the conversation understands', () => {
    expect(buttonToText('register')).toBe('register');
    expect(buttonToText('learn_more')).toBe('learn more');
    expect(buttonToText('GST_YES')).toBe('1');
    expect(buttonToText('cancel')).toBe('cancel');
    expect(buttonToText('retail')).toBe('retail');
    expect(buttonToText('unknown_id')).toBeNull();
    expect(buttonToText(null)).toBeNull();
  });
  test('a list pick (ListId) is read as the tap id', () => {
    const m = parseInboundMessage({
      MessageSid: 'SM1',
      From: 'whatsapp:+919811111111',
      Body: 'Retail shop',
      ListId: 'retail',
    });
    expect(m?.buttonPayload).toBe('retail');
  });
});

describe('twilio api helpers', () => {
  test('typing indicator posts the message id for whatsapp', async () => {
    let seen: { url: string; body: string } | undefined;
    const ok = await sendTypingIndicator(creds, 'SM123', (async (
      url: string,
      init: RequestInit,
    ) => {
      seen = { url, body: String(init.body) };
      return json({});
    }) as never);
    expect(ok).toBe(true);
    expect(seen?.url).toContain('/v2/Indicators/Typing.json');
    expect(seen?.body).toContain('messageId=SM123');
    expect(seen?.body).toContain('channel=whatsapp');
  });
  test('typing indicator never throws', async () => {
    expect(
      await sendTypingIndicator(creds, 'SM1', (async () => {
        throw new Error('net');
      }) as never),
    ).toBe(false);
    expect(
      await sendTypingIndicator(creds, 'SM1', (async () =>
        json({}, 400)) as never),
    ).toBe(false);
  });

  test('template directory finds SIDs by name and caches them', async () => {
    let calls = 0;
    let t = 0;
    const dir = new TemplateDirectory(
      creds,
      (async () => {
        calls++;
        return json({
          contents: [{ sid: 'HX1', friendly_name: 'bb_welcome' }],
        });
      }) as never,
      1000,
      () => t,
    );
    expect(await dir.sidFor('bb_welcome')).toBe('HX1');
    expect(await dir.sidFor('bb_missing')).toBeNull();
    expect(calls).toBe(1);
    t = 2000;
    await dir.sidFor('bb_welcome');
    expect(calls).toBe(2);
  });
  test('template directory survives an outage', async () => {
    const dir = new TemplateDirectory(creds, (async () => {
      throw new Error('down');
    }) as never);
    expect(await dir.sidFor('bb_welcome')).toBeNull();
  });

  test('sendContentTemplate sends the SID and JSON variables', async () => {
    let body = '';
    const sid = await sendContentTemplate(
      creds,
      {
        from: '+919584558455',
        to: 'whatsapp:+919811111111',
        contentSid: 'HX9',
        variables: { '1': 'x' },
      },
      (async (_u: string, init: RequestInit) => {
        body = String(init.body);
        return json({ sid: 'SMabc' });
      }) as never,
    );
    expect(sid).toBe('SMabc');
    const p = new URLSearchParams(body);
    expect(p.get('From')).toBe('whatsapp:+919584558455');
    expect(p.get('To')).toBe('whatsapp:+919811111111');
    expect(p.get('ContentSid')).toBe('HX9');
    expect(p.get('ContentVariables')).toBe('{"1":"x"}');
  });
});

describe('reply sender', () => {
  const config = {
    notificationProvider: 'twilio',
    twilioAccountSid: 'ACtest',
    twilioAuthToken: 'tok',
    twilioPhoneNumber: '+919584558455',
  } as never;

  function build(opts: { sid: string | null; templateResult: string | null }) {
    const recorded: { id: string; body: string }[] = [];
    const sentTemplates: string[] = [];
    const texts: { body: string; wait: boolean | undefined }[] = [];
    const provider = {
      name: 'fake',
      sendText: async (p: { body: string; waitForDelivery?: boolean }) => {
        texts.push({ body: p.body, wait: p.waitForDelivery });
        return { success: true, providerMessageId: 'SMtext' };
      },
    };
    const send = createReplySender(
      config,
      {
        recordOutbound: async (r) =>
          void recorded.push({ id: r.providerMessageId, body: r.body }),
      },
      {
        provider: provider as never,
        directory: { sidFor: async () => opts.sid },
        sendTemplate: (async (_c: unknown, i: { contentSid: string }) => {
          sentTemplates.push(i.contentSid);
          return opts.templateResult;
        }) as never,
      },
    );
    return { send, recorded, sentTemplates, texts };
  }

  test('a menu is sent as its template (buttons) and recorded as text', async () => {
    const { send, recorded, sentTemplates, texts } = build({
      sid: 'HX1',
      templateResult: 'SMtpl',
    });
    await send('+919811111111', MESSAGES.welcome);
    expect(sentTemplates).toEqual(['HX1']);
    expect(texts).toEqual([]);
    expect(recorded).toEqual([{ id: 'SMtpl', body: MESSAGES.welcome }]);
  });

  test('if the template is missing the plain text goes out, without waiting for delivery', async () => {
    const { send, sentTemplates, texts } = build({
      sid: null,
      templateResult: null,
    });
    await send('+919811111111', MESSAGES.welcome);
    expect(sentTemplates).toEqual([]);
    expect(texts).toEqual([{ body: MESSAGES.welcome, wait: false }]);
  });

  test('if sending the template fails the plain text is the fallback', async () => {
    const { send, texts } = build({ sid: 'HX1', templateResult: null });
    await send('+919811111111', MESSAGES.askGst);
    expect(texts).toHaveLength(1);
  });

  test('ordinary replies never use a template', async () => {
    const { send, sentTemplates, texts } = build({
      sid: 'HX1',
      templateResult: 'SM',
    });
    await send('+919811111111', 'What is your name?');
    expect(sentTemplates).toEqual([]);
    expect(texts[0]?.wait).toBe(false);
  });
});

describe('webhook: button taps and typing', () => {
  const PUBLIC = 'https://api.example.com';
  const PREFIX = '/api/v1/webhooks/whatsapp';
  async function run(params: Record<string, string>) {
    const seen: { body: string | null }[] = [];
    const typing: string[] = [];
    const app = Fastify();
    registerErrorHandler(app);
    await app.register(
      createWhatsAppWebhookRoutes({
        config: { twilioAuthToken: 'tok', publicApiUrl: PUBLIC },
        store: {
          recordInbound: async (m: { body: string | null }) => {
            seen.push({ body: m.body });
            return true;
          },
          recordOutbound: async () => {},
          updateStatus: async () => {},
          getRecentTurns: async () => [],
          claimNextJob: async () => null,
          getMessage: async () => null,
          completeJob: async () => {},
          failJob: async () => {},
          recoverStuckJobs: async () => 0,
        } as never,
        onInbound: (m) => typing.push(m.messageSid),
      }),
      { prefix: PREFIX },
    );
    const url = `${PREFIX}/twilio`;
    const res = await app.inject({
      method: 'POST',
      url,
      headers: {
        'content-type': 'application/x-www-form-urlencoded',
        'x-twilio-signature': signTwilioRequest(
          'tok',
          `${PUBLIC}${url}`,
          params,
        ),
      },
      payload: new URLSearchParams(params).toString(),
    });
    return { res, seen, typing };
  }

  test('a button tap is stored as the equivalent typed answer, and typing is triggered', async () => {
    const { res, seen, typing } = await run({
      MessageSid: 'SM1',
      From: 'whatsapp:+919811111111',
      Body: 'Register my business',
      ButtonPayload: 'register',
    });
    expect(res.statusCode).toBe(200);
    expect(seen[0]?.body).toBe('register');
    expect(typing).toEqual(['SM1']);
  });
  test('plain text is untouched', async () => {
    const { seen } = await run({
      MessageSid: 'SM2',
      From: 'whatsapp:+919811111111',
      Body: 'hello',
    });
    expect(seen[0]?.body).toBe('hello');
  });
});
