import { beforeEach, describe, expect, test } from 'bun:test';
import { z } from 'zod';
import { ToolRegistry } from '../../../src/modules/ai-assistant/tool-registry';
import type {
  LlmClient,
  LlmContent,
} from '../../../src/modules/ai-assistant/types';
import {
  createAssistantHandler,
  REPLIES,
  toHistory,
} from '../../../src/modules/whatsapp/assistant.handler';
import {
  AccessService,
  type IdentityStore,
} from '../../../src/modules/whatsapp/identity';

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
  return createAssistantHandler({
    access: new AccessService(identity),
    identity,
    store: { getRecentTurns: async () => opts?.turns ?? [] },
    send: async (_to, body) => {
      if (opts?.sendFails) throw new Error('send failed: X');
      sent.push(body);
    },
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
    const onboarding = {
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
    return { handler, started };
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

  test('a licensed owner never sees onboarding and reaches the AI', async () => {
    setUpOwner();
    const { handler, started } = buildWithOnboarding();
    await handler(message('what is gst?'), { log });
    expect(started).toEqual([]);
    expect(sent).toEqual(['Hello owner']);
  });
});
