import { beforeEach, describe, expect, test } from 'bun:test';
import { z } from 'zod';
import type { ConfirmationService } from '../../../src/modules/ai-assistant/actions/confirmation';
import { ToolRegistry } from '../../../src/modules/ai-assistant/tool-registry';
import type {
  LlmClient,
  LlmContent,
} from '../../../src/modules/ai-assistant/types';
import type { MediaIntake } from '../../../src/modules/media/intake';
import {
  createAssistantHandler,
  MEDIA_NOTE,
  REPLIES,
  toHistory,
} from '../../../src/modules/whatsapp/assistant.handler';
import {
  AccessService,
  type IdentityStore,
} from '../../../src/modules/whatsapp/identity';
import type { ReplySender } from '../../../src/modules/whatsapp/reply-sender';

const PHONE = '+919811111111';
const log = { info() {}, error() {}, warn() {}, debug() {} } as never;
const message = (body: string | null, numMedia = 0) => ({
  id: 'm1',
  phoneE164: PHONE,
  body,
  numMedia,
  mediaJson: null,
});

class FakeIdentity implements IdentityStore {
  accounts = new Map<string, string>();
  identities = new Map<
    string,
    { accountId: string; activeBusinessId: string | null }
  >();
  revoked = new Set<string>();
  owned = new Map<string, { id: string; name: string }[]>();
  licensed = new Set<string>();
  async findAccountIdByPhone(p: string) {
    return this.accounts.get(p) ?? null;
  }
  async findActiveIdentity(p: string) {
    return this.identities.get(p) ?? null;
  }
  async activateIdentity(p: string, a: string) {
    this.identities.set(p, { accountId: a, activeBusinessId: null });
  }
  async listIdentities(a: string) {
    return [...this.identities.entries()]
      .filter(([, v]) => v.accountId === a)
      .map(([phone], i) => ({
        id: `i${i}`,
        phoneE164: phone,
        linkedAt: new Date(i),
      }));
  }
  async hasRevokedIdentity(p: string) {
    return this.revoked.has(p);
  }
  async revokeIdentity(p: string) {
    this.identities.delete(p);
    this.revoked.add(p);
  }
  async setActiveBusiness(p: string, b: string) {
    const i = this.identities.get(p);
    if (i) i.activeBusinessId = b;
  }
  async listOwnedBusinesses(a: string) {
    return this.owned.get(a) ?? [];
  }
  async isLicensed(a: string) {
    return this.licensed.has(a);
  }
}

let identity: FakeIdentity;
let sent: string[];
let llmCalls: LlmContent[][];
let llmImpl: LlmClient['generate'];

function build(opts?: {
  sendFails?: boolean;
  turns?: { direction: 'inbound' | 'outbound'; body: string }[];
  media?: MediaIntake;
  confirm?: ConfirmationService;
  confirmSend?: (to: string, body: string) => Promise<void>;
}) {
  const registry = () =>
    new ToolRegistry(
      [
        {
          name: 'ping',
          description: 'x',
          kind: 'read',
          input: z.object({}).strict(),
          run: async () => ({ ok: true }),
        },
      ],
      { isLicensed: async () => true },
    );
  const send = (async (_to: string, body: string) => {
    if (opts?.sendFails) throw new Error('send failed: X');
    sent.push(body);
  }) as ReplySender;
  if (opts?.confirmSend) send.confirm = opts.confirmSend;
  return createAssistantHandler({
    media: opts?.media,
    confirmation: opts?.confirm,
    access: new AccessService(identity),
    identity,
    store: { getRecentTurns: async () => opts?.turns ?? [] },
    send,
    llm: {
      generate: (i) => {
        llmCalls.push([...i.contents]);
        return llmImpl(i);
      },
    },
    buildRegistry: registry,
    now: () => new Date('2026-11-29T10:00:00Z'),
  });
}

const answer =
  (text: string): LlmClient['generate'] =>
  async () => ({
    content: { role: 'model', parts: [{ text }] },
    usage: { inputTokens: 1, outputTokens: 1 },
  });

function setUpOwner(businesses = [{ id: 'b1', name: 'Shop' }]) {
  identity.accounts.set(PHONE, 'acc1');
  identity.owned.set('acc1', businesses);
  identity.licensed.add('acc1');
}

beforeEach(() => {
  identity = new FakeIdentity();
  sent = [];
  llmCalls = [];
  llmImpl = answer('Hello owner');
});

describe('refusals (the LLM is never called)', () => {
  test('unknown number', async () => {
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.unknownNumber]);
    expect(llmCalls).toHaveLength(0);
  });
  test('not an owner', async () => {
    identity.accounts.set(PHONE, 'acc1');
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.notOwner]);
    expect(llmCalls).toHaveLength(0);
  });
  test('no paid licence', async () => {
    identity.accounts.set(PHONE, 'acc1');
    identity.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.notLicensed]);
    expect(llmCalls).toHaveLength(0);
  });
  test('access switched off', async () => {
    identity.accounts.set(PHONE, 'acc1');
    identity.revoked.add(PHONE);
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.accessDisabled]);
  });
});

describe('allowed owner', () => {
  test('gets an AI answer; history and the new message reach the model', async () => {
    setUpOwner();
    const turns = [
      { direction: 'inbound' as const, body: 'earlier question' },
      { direction: 'outbound' as const, body: 'earlier answer' },
    ];
    await build({ turns })(message('what is a challan?'), { log });
    expect(sent).toEqual(['Hello owner']);
    expect(llmCalls[0]).toHaveLength(3);
    expect(JSON.stringify(llmCalls[0]?.at(-1))).toContain('what is a challan?');
  });

  test('media-only message gets a friendly text-only reply, no AI call', async () => {
    setUpOwner();
    await build()(message(null, 1), { log });
    expect(sent).toEqual([REPLIES.media]);
    expect(llmCalls).toHaveLength(0);
  });

  test('an LLM failure answers the user and does not throw (no job retry loop)', async () => {
    setUpOwner();
    llmImpl = async () => {
      throw new Error('Gemini HTTP 503');
    };
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.trouble]);
  });

  test('a failed WhatsApp send throws so the job is retried', async () => {
    setUpOwner();
    await expect(
      build({ sendFails: true })(message('hi'), { log }),
    ).rejects.toThrow('send failed');
  });
});

describe('commands', () => {
  test('STOP opts the number out, even before any other check', async () => {
    setUpOwner();
    await build()(message('stop'), { log });
    expect(sent).toEqual([REPLIES.stopped]);
    expect(identity.revoked.has(PHONE)).toBe(true);
    sent.length = 0;
    await build()(message('hi'), { log });
    expect(sent).toEqual([REPLIES.accessDisabled]);
  });

  test('several businesses: asks, accepts a number, then remembers', async () => {
    setUpOwner([
      { id: 'b1', name: 'Alpha' },
      { id: 'b2', name: 'Beta' },
    ]);
    await build()(message('hi'), { log });
    expect(sent[0]).toContain('1. Alpha');
    expect(sent[0]).toContain('2. Beta');
    await build()(message('2'), { log });
    expect(sent[1]).toBe('Using Beta. How can I help?');
    await build()(message('what is gst?'), { log });
    expect(sent[2]).toBe('Hello owner');
    expect(llmCalls).toHaveLength(1);
  });

  test('"switch 1" changes business for an allowed owner', async () => {
    setUpOwner([
      { id: 'b1', name: 'Alpha' },
      { id: 'b2', name: 'Beta' },
    ]);
    identity.identities.set(PHONE, {
      accountId: 'acc1',
      activeBusinessId: 'b2',
    });
    await build()(message('switch 1'), { log });
    expect(sent).toEqual(['Switched to Alpha. How can I help?']);
    expect(identity.identities.get(PHONE)?.activeBusinessId).toBe('b1');
  });

  test('"switch" with one business just says so', async () => {
    setUpOwner();
    await build()(message('switch'), { log });
    expect(sent).toEqual(['You have one business: Shop.']);
  });
});

describe('toHistory', () => {
  test('alternates roles, merges neighbours and drops leading model turns', () => {
    const history = toHistory([
      { direction: 'outbound', body: 'orphan' },
      { direction: 'inbound', body: 'a' },
      { direction: 'inbound', body: 'b' },
      { direction: 'outbound', body: 'c' },
    ]);
    expect(history.map((h) => h.role)).toEqual(['user', 'model']);
    expect(history[0]?.parts).toEqual([{ text: 'a' }, { text: 'b' }]);
  });
});

describe('with onboarding enabled', () => {
  type Entry = { kind: string; accountId?: string };
  function buildWithOnboarding(session = false) {
    const started: Entry[] = [];
    const cancelled: string[] = [];
    const onboarding = {
      cancel: async (p: string) => {
        cancelled.push(p);
      },
      handle: async (_p: string, text: string) =>
        session ? [`onboarding got: ${text}`] : null,
      start: async (_p: string, entry: Entry) => {
        started.push(entry);
        return ['first message', 'second message'];
      },
    };
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: async (_to, body) => {
        sent.push(body);
      },
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      onboarding: onboarding as never,
    });
    return { handler, started, cancelled };
  }

  test('an unknown number starts onboarding and gets every reply, in order', async () => {
    const { handler, started } = buildWithOnboarding();
    await handler(message('hi'), { log });
    expect(started).toEqual([{ kind: 'new_number' }]);
    expect(sent).toEqual(['first message', 'second message']);
  });

  test('a person in the middle of sign-up is routed to onboarding, not the AI', async () => {
    const { handler, started } = buildWithOnboarding(true);
    await handler(message('Sharma Traders'), { log });
    expect(sent).toEqual(['onboarding got: Sharma Traders']);
    expect(started).toEqual([]);
    expect(llmCalls).toHaveLength(0);
  });

  test('a registered account without a business starts the business setup', async () => {
    identity.accounts.set(PHONE, 'acc1');
    const { handler, started } = buildWithOnboarding();
    await handler(message('hi'), { log });
    expect(started).toEqual([
      { kind: 'account_without_business', accountId: 'acc1' },
    ]);
  });

  test('an unlicensed owner is offered plans instead of a dead-end message', async () => {
    identity.accounts.set(PHONE, 'acc1');
    identity.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    const { handler, started } = buildWithOnboarding();
    await handler(message('hi'), { log });
    expect(started).toEqual([{ kind: 'unlicensed_owner', accountId: 'acc1' }]);
  });

  test('STOP still wins over an active onboarding session', async () => {
    const { handler } = buildWithOnboarding(true);
    await handler(message('stop'), { log });
    expect(sent).toEqual([REPLIES.stopped]);
  });

  test('a licensed owner stuck in an old sign-up session is dropped into the assistant', async () => {
    setUpOwner();
    const { handler, cancelled } = buildWithOnboarding(true);
    await handler(message('hi'), { log });
    expect(cancelled).toEqual([PHONE]);
    expect(sent).toEqual(['Hello owner']);
  });

  test('a licensed owner never sees onboarding and reaches the AI', async () => {
    setUpOwner();
    const { handler, started } = buildWithOnboarding();
    await handler(message('what is gst?'), { log });
    expect(started).toEqual([]);
    expect(sent).toEqual(['Hello owner']);
  });
});

describe('a tap on an old welcome menu', () => {
  test('is answered directly instead of restarting the menu', async () => {
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: async (_to, body) => {
        sent.push(body);
      },
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      onboarding: {
        handle: async (_p: string, text: string) =>
          text === 'learn more' ? ['about billing baba'] : null,
        start: async () => ['WELCOME MENU'],
      } as never,
    });
    await handler(message('learn more'), { log });
    expect(sent).toEqual(['about billing baba']);
    sent.length = 0;
    await handler(message('hello'), { log });
    expect(sent).toEqual(['WELCOME MENU']);
  });
});

describe('linking another number', () => {
  const NEWPHONE = '+919777777777';
  function buildWithLink(result: unknown) {
    const redeemed: [string, string][] = [];
    const link = {
      redeem: async (p: string, c: string) => {
        redeemed.push([p, c]);
        return result;
      },
    };
    const cancelled: string[] = [];
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: async (_to, body) => {
        sent.push(body);
      },
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      link: link as never,
      onboarding: {
        handle: async () => null,
        start: async () => ['x'],
        cancel: async (p: string) => void cancelled.push(p),
      } as never,
    });
    return { handler, redeemed, cancelled };
  }
  const msg = (body: string) => ({
    id: 'm',
    phoneE164: NEWPHONE,
    body,
    numMedia: 0,
    mediaJson: null,
  });

  test('"LINK 12345678" redeems the code and confirms with the business name', async () => {
    identity.owned.set('acc9', [{ id: 'b1', name: 'Sharma Traders' }]);
    const { handler, redeemed, cancelled } = buildWithLink({
      kind: 'linked',
      accountId: 'acc9',
    });
    await handler(msg('link 12345678'), { log });
    expect(redeemed).toEqual([[NEWPHONE, '12345678']]);
    expect(cancelled).toEqual([NEWPHONE]);
    expect(sent[0]).toContain('now linked');
    expect(sent[0]).toContain('Sharma Traders');
  });

  test.each([
    ['invalid_code', 'not valid or has expired'],
    ['too_many_attempts', 'Too many wrong codes'],
    ['limit_reached', 'already has 3 WhatsApp numbers'],
    ['already_linked_elsewhere', 'already linked to a different'],
  ])('%s gets its own explanation', async (kind, text) => {
    const { handler } = buildWithLink({ kind });
    await handler(msg('LINK 12345678'), { log });
    expect(sent[0]).toContain(text);
  });

  test('ordinary messages never touch the link service', async () => {
    const { handler, redeemed } = buildWithLink({
      kind: 'linked',
      accountId: 'x',
    });
    await handler(msg('hello'), { log });
    expect(redeemed).toEqual([]);
  });
});

describe('PDF after a confirmed document', () => {
  function build(pdfOk: boolean) {
    const pdfs: { phone: string; number: string; type: string }[] = [];
    const confirmation = {
      pending: async () => null,
      handle: async () => ({
        kind: 'done' as const,
        reply: '✅ Invoice INV-9 created',
        document: {
          id: 'd9',
          number: 'INV-9',
          label: 'Invoice',
          type: 'tax_invoice',
          total: '900',
          partyName: 'Sharma',
        },
      }),
    };
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: (async (_to: string, body: string) => {
        sent.push(body);
      }) as never,
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      confirmation: confirmation as never,
      sendDocument: async (phone, doc) => {
        pdfs.push({ phone, number: doc.number, type: doc.type });
        return pdfOk;
      },
    });
    return { handler, pdfs };
  }

  test('the invoice confirmation is followed by its PDF', async () => {
    setUpOwner();
    const { handler, pdfs } = build(true);
    await handler(message('1'), { log });
    expect(sent).toEqual(['✅ Invoice INV-9 created']);
    expect(pdfs).toEqual([
      { phone: PHONE, number: 'INV-9', type: 'tax_invoice' },
    ]);
  });

  test('if the PDF cannot be sent the invoice stays created and the owner is told how to get it', async () => {
    setUpOwner();
    const { handler } = build(false);
    await handler(message('1'), { log });
    expect(sent[0]).toBe('✅ Invoice INV-9 created');
    expect(sent[1]).toContain('send PDF INV-9');
  });
});

describe('invoice confirmation flow', () => {
  type P = { id: string; previewText: string };
  function buildWithConfirmation() {
    let pending: P | null = null;
    const handled: string[] = [];
    const confirmations: string[] = [];
    const confirmation = {
      pending: async () => pending,
      handle: async (_p: string, text: string) => {
        handled.push(text);
        if (pending && text === '1') {
          pending = null;
          return { kind: 'done', reply: '✅ Invoice INV-9 created' };
        }
        return null;
      },
    };
    const send = Object.assign(
      async (_to: string, body: string) => {
        sent.push(body);
      },
      {
        confirm: async (_to: string, preview: string) =>
          void confirmations.push(preview),
      },
    );
    // The model "prepares" something during its turn.
    const llm = {
      generate: async () => {
        pending = {
          id: 'a1',
          previewText: 'Sales invoice for Sharma\nTotal: ₹900',
        };
        return {
          content: {
            role: 'model' as const,
            parts: [{ text: 'Sure, preparing it.' }],
          },
          usage: { inputTokens: 1, outputTokens: 1 },
        };
      },
    };
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: send as never,
      llm: llm as never,
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      confirmation: confirmation as never,
    });
    return { handler, handled, confirmations };
  }

  test('a prepared action is shown as the exact preview with buttons, not as model prose', async () => {
    setUpOwner();
    const { handler, confirmations } = buildWithConfirmation();
    await handler(message('Sharma ko 10 kg chawal ka bill bana do'), { log });
    expect(confirmations).toEqual(['Sales invoice for Sharma\nTotal: ₹900']);
    expect(sent).toEqual([]); // the model's own sentence is not sent
  });

  test('the next message (Confirm) is handled by the confirmation step, not the AI', async () => {
    setUpOwner();
    const { handler, handled } = buildWithConfirmation();
    await handler(message('bill bana do'), { log });
    sent.length = 0;
    llmCalls.length = 0;
    await handler(message('1'), { log });
    expect(handled).toContain('1');
    expect(sent).toEqual(['✅ Invoice INV-9 created']);
  });
});

describe('usage tracking and the daily cap', () => {
  function build(used: number, cap?: number) {
    const recorded: {
      accountId: string;
      usage: { inputTokens: number; outputTokens: number; llmCalls: number };
    }[] = [];
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: (async (_to: string, body: string) => {
        sent.push(body);
      }) as never,
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      usage: {
        tokensToday: async () => used,
        record: async (
          accountId: string,
          usage: {
            inputTokens: number;
            outputTokens: number;
            llmCalls: number;
          },
        ) => void recorded.push({ accountId, usage }),
      } as never,
      dailyTokenCap: cap,
    });
    return { handler, recorded };
  }

  test('each AI turn is recorded against the account', async () => {
    setUpOwner();
    const { handler, recorded } = build(0);
    await handler(message('what is gst?'), { log });
    expect(sent).toEqual(['Hello owner']);
    expect(recorded).toEqual([
      {
        accountId: 'acc1',
        usage: { inputTokens: 1, outputTokens: 1, llmCalls: 1 },
      },
    ]);
  });

  test('an account over the daily cap is paused without calling the model', async () => {
    setUpOwner();
    const { handler, recorded } = build(5_000, 5_000);
    await handler(message('what is gst?'), { log });
    expect(sent[0]).toContain('pausing until tomorrow');
    expect(llmCalls).toHaveLength(0);
    expect(recorded).toEqual([]);
  });

  test('the default cap is generous (3 million tokens)', async () => {
    setUpOwner();
    const { handler } = build(2_999_999);
    await handler(message('hello'), { log });
    expect(sent).toEqual(['Hello owner']);
  });
});

describe('voice, photos and files', () => {
  const usage = { inputTokens: 0, outputTokens: 0 };
  const media =
    (r: Awaited<ReturnType<MediaIntake>>): MediaIntake =>
    async () =>
      r;
  const withMedia = (body: string | null = null) => ({
    ...message(body, 1),
    mediaJson: [
      { url: 'https://api.twilio.com/m/1', content_type: 'audio/ogg' },
    ],
  });

  test('voice: the answer starts with what was heard and the transcript reaches the model', async () => {
    setUpOwner();
    llmImpl = answer('Which Rahul do you mean?');
    await build({
      media: media({
        kind: 'turn',
        userText: '[Voice note...]\nRahul ko 5 pipe',
        heard: 'Rahul ko 5 pipe 500 rupaye ke rate se bech do',
        fromFile: false,
        fileNote: null,
        notices: [],
        usage,
      }),
    })(withMedia(), { log });
    expect(sent[0]).toStartWith(
      'I heard: "Rahul ko 5 pipe 500 rupaye ke rate se bech do"',
    );
    expect(sent[0]).toContain('Which Rahul do you mean?');
    expect(JSON.stringify(llmCalls[0]?.at(-1))).toContain('Rahul ko 5 pipe');
  });

  test('a prepared preview from a voice note also starts with "I heard"', async () => {
    setUpOwner();
    llmImpl = answer('ok');
    const shown: string[] = [];
    let pending: { id: string; previewText: string } | null = null;
    const confirm = {
      pending: async () => pending,
      handle: async () => null,
    } as unknown as ConfirmationService;
    llmImpl = async () => {
      pending = {
        id: 'p1',
        previewText: 'Sales invoice for Rahul\nTotal: Rs 2,500',
      };
      return {
        content: { role: 'model', parts: [{ text: 'Prepared.' }] },
        usage: { inputTokens: 1, outputTokens: 1 },
      };
    };
    await build({
      confirm,
      confirmSend: async (_to, body) => {
        shown.push(body);
      },
      media: media({
        kind: 'turn',
        userText: 'x',
        heard: 'Rahul ko 5 pipe',
        fromFile: false,
        fileNote: null,
        notices: [],
        usage,
      }),
    })(withMedia(), { log });
    expect(shown[0]).toStartWith('I heard: "Rahul ko 5 pipe"');
    expect(shown[0]).toContain('Sales invoice for Rahul');
  });

  test('a photo-based preview asks the owner to check the details', async () => {
    setUpOwner();
    llmImpl = answer('Who is the customer?');
    await build({
      media: media({
        kind: 'turn',
        userText: 'x',
        heard: null,
        fromFile: true,
        fileNote: null,
        notices: [],
        usage,
      }),
    })(withMedia(), { log });
    expect(sent[0]).toContain('I read this from your file');
  });

  test('a direct reply (stored file, rejected voice note) skips the model', async () => {
    setUpOwner();
    await build({
      media: media({ kind: 'reply', text: 'Saved to your Drive', usage }),
    })(withMedia(), { log });
    expect(sent).toEqual(['Saved to your Drive']);
    expect(llmCalls).toHaveLength(0);
  });

  test('a voice "yes" cannot confirm a financial action', async () => {
    setUpOwner();
    let handled = false;
    const confirm = {
      pending: async () => ({ id: 'p1', previewText: 'x' }),
      handle: async () => {
        handled = true;
        return { kind: 'done', reply: 'created' };
      },
    } as unknown as ConfirmationService;
    llmImpl = answer('Please tap Confirm.');
    await build({
      confirm,
      media: media({
        kind: 'turn',
        userText: 'haan kar do',
        heard: 'haan kar do',
        fromFile: false,
        fileNote: null,
        notices: [],
        usage,
      }),
    })(withMedia(), { log });
    expect(handled).toBe(false);
  });

  test('an intake crash answers the user and does not throw', async () => {
    setUpOwner();
    await build({
      media: async () => {
        throw new Error('boom');
      },
    })(withMedia(), { log });
    expect(sent).toEqual([REPLIES.trouble]);
  });
});

describe('payment confirmation re-sends the updated invoice PDF', () => {
  test('the settled invoice is sent again, rebuilt (fresh)', async () => {
    setUpOwner();
    const sentDocs: { number: string; fresh?: boolean }[] = [];
    const confirm = {
      pending: async () => null,
      handle: async () => ({
        kind: 'done',
        reply: '✅ Payment of ₹500 recorded.',
        settled: [
          {
            id: 'd1',
            number: 'INV3',
            type: 'bill_of_supply',
            partyName: 'Rahul',
          },
        ],
      }),
    } as unknown as ConfirmationService;
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: { getRecentTurns: async () => [] },
      send: async (_to, body) => {
        sent.push(body);
      },
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      confirmation: confirm,
      sendDocument: async (_p, d) => {
        sentDocs.push({ number: d.number, fresh: d.fresh });
        return true;
      },
    });
    await handler(message('1'), { log });
    expect(sentDocs).toEqual([{ number: 'INV3', fresh: true }]);
  });
});

describe('carrying on after a new party or item is saved', () => {
  const confirmDone = (continues: boolean) =>
    ({
      pending: async () => null,
      handle: async () => ({
        kind: 'done',
        reply: '✅ Party added: NAITIK SHAH (9810000000).',
        continues,
      }),
    }) as unknown as ConfirmationService;

  test('the original request continues without the owner repeating it', async () => {
    setUpOwner();
    llmImpl = answer('The service is not in your inventory. Add it?');
    await build({ confirm: confirmDone(true) })(message('1'), { log });
    expect(sent[0]).toBe('✅ Party added: NAITIK SHAH (9810000000).');
    expect(sent[1]).toStartWith('Carrying on with your request:');
    expect(JSON.stringify(llmCalls[0]?.at(-1))).toContain(
      'carry on with it NOW',
    );
  });

  test('nothing is sent when there is nothing left to do', async () => {
    setUpOwner();
    llmImpl = answer('NOTHING_LEFT');
    await build({ confirm: confirmDone(true) })(message('1'), { log });
    expect(sent).toEqual(['✅ Party added: NAITIK SHAH (9810000000).']);
  });

  test('confirming a finished document does not trigger a follow-up turn', async () => {
    setUpOwner();
    await build({ confirm: confirmDone(false) })(message('1'), { log });
    expect(llmCalls).toHaveLength(0);
  });
});

describe('context across voice notes', () => {
  test('what a voice note said is stored so the next turn keeps the context', async () => {
    setUpOwner();
    const stored: string[] = [];
    const handler = createAssistantHandler({
      access: new AccessService(identity),
      identity,
      store: {
        getRecentTurns: async () => [],
        setInboundBody: async (_id: string, body: string) => {
          stored.push(body);
        },
      },
      send: async (_to, body) => {
        sent.push(body);
      },
      llm: { generate: (i) => llmImpl(i) },
      buildRegistry: () =>
        new ToolRegistry([], { isLicensed: async () => true }),
      media: async () => ({
        kind: 'turn',
        userText: 'x',
        heard: 'Rahul traders ke saare quotations bhejo',
        fromFile: false,
        fileNote: null,
        notices: [],
        usage: { inputTokens: 0, outputTokens: 0 },
      }),
    });
    llmImpl = answer('ok');
    await handler(
      {
        ...message(null, 1),
        mediaJson: [
          { url: 'https://api.twilio.com/m', content_type: 'audio/ogg' },
        ],
      },
      { log },
    );
    expect(stored).toEqual([
      '[Voice: Rahul traders ke saare quotations bhejo]',
    ]);
    // On a retry the stored note is not mistaken for a caption.
    expect(MEDIA_NOTE.test(stored[0] ?? '')).toBe(true);
  });

  test('history with a stored voice note starts with the user turn and keeps the answer', () => {
    const out = toHistory([
      {
        direction: 'inbound',
        body: '[Voice: Rahul traders ke quotations bhejo]',
      },
      {
        direction: 'outbound',
        body: 'Rahul Traders ke dono invoices bhej diye hain.',
      },
    ]);
    expect(out.map((m) => m.role)).toEqual(['user', 'model']);
  });
});

describe('history hygiene', () => {
  test('old sign-up menus and button taps are not shown to the model', () => {
    const out = toHistory([
      { direction: 'inbound', body: 'hi' },
      {
        direction: 'outbound',
        body: 'Namaste! Welcome to Billing Baba. How can I help you today?',
      },
      { direction: 'inbound', body: 'existing' },
      {
        direction: 'outbound',
        body: 'Welcome back! If this is the number you registered with...',
      },
      {
        direction: 'outbound',
        body: 'Please type your reply. You can type CANCEL anytime.',
      },
      { direction: 'inbound', body: 'aaj ka business kaisa raha' },
    ]);
    expect(JSON.stringify(out)).not.toContain('Welcome');
    expect(JSON.stringify(out)).toContain('aaj ka business');
  });
});
