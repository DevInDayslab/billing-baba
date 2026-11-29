import { beforeEach, describe, expect, test } from 'bun:test';
import Fastify, { type FastifyInstance } from 'fastify';
import { registerErrorHandler } from '../../../src/middleware/error.middleware';
import { signTwilioRequest } from '../../../src/modules/whatsapp/twilio-webhook';
import type {
  ClaimedJob,
  StoredMessage,
  WhatsAppStore,
} from '../../../src/modules/whatsapp/whatsapp.repository';
import { createWhatsAppWebhookRoutes } from '../../../src/modules/whatsapp/whatsapp.routes';
import { processNextJob } from '../../../src/modules/whatsapp/whatsapp.worker';

const TOKEN = 'test_auth_token_123';
const PUBLIC = 'https://api.example.com';
const PREFIX = '/api/v1/webhooks/whatsapp';

class FakeStore implements WhatsAppStore {
  seen = new Set<string>();
  inbound: string[] = [];
  statuses: [string, string, string | null][] = [];
  queue: ClaimedJob[] = [];
  messages = new Map<string, StoredMessage>();
  completed: string[] = [];
  failed: { jobId: string; attempts: number; max: number; error: string }[] =
    [];

  async recordInbound(m: { messageSid: string }) {
    if (this.seen.has(m.messageSid)) return false;
    this.seen.add(m.messageSid);
    this.inbound.push(m.messageSid);
    return true;
  }
  async recordOutbound() {}
  async updateStatus(sid: string, status: string, err: string | null) {
    this.statuses.push([sid, status, err]);
  }
  async getRecentTurns() {
    return [];
  }
  async claimNextJob() {
    return this.queue.shift() ?? null;
  }
  async getMessage(id: string) {
    return this.messages.get(id) ?? null;
  }
  async completeJob(id: string) {
    this.completed.push(id);
  }
  async failJob(jobId: string, attempts: number, max: number, error: string) {
    this.failed.push({ jobId, attempts, max, error });
  }
  async recoverStuckJobs() {
    return 0;
  }
}

function form(params: Record<string, string>): string {
  return new URLSearchParams(params).toString();
}

let app: FastifyInstance;
let store: FakeStore;

async function post(
  path: string,
  params: Record<string, string>,
  opts?: { signWith?: string; skipSig?: boolean },
) {
  const url = `${PREFIX}${path}`;
  const headers: Record<string, string> = {
    'content-type': 'application/x-www-form-urlencoded',
  };
  if (!opts?.skipSig)
    headers['x-twilio-signature'] = signTwilioRequest(
      opts?.signWith ?? TOKEN,
      `${PUBLIC}${url}`,
      params,
    );
  return app.inject({ method: 'POST', url, headers, payload: form(params) });
}

beforeEach(async () => {
  store = new FakeStore();
  app = Fastify();
  registerErrorHandler(app);
  await app.register(
    createWhatsAppWebhookRoutes({
      config: { twilioAuthToken: TOKEN, publicApiUrl: PUBLIC },
      store,
    }),
    { prefix: PREFIX },
  );
  await app.ready();
});

describe('POST /twilio', () => {
  const msg = {
    MessageSid: 'SM100',
    From: 'whatsapp:+919811111111',
    To: 'whatsapp:+919584558455',
    Body: 'Hi',
  };

  test('valid message: 200 empty TwiML and stored once', async () => {
    const res = await post('/twilio', msg);
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toContain('text/xml');
    expect(res.body).toContain('<Response></Response>');
    expect(store.inbound).toEqual(['SM100']);
  });

  test('retry of the same MessageSid is acknowledged but not re-queued', async () => {
    await post('/twilio', msg);
    const again = await post('/twilio', msg);
    expect(again.statusCode).toBe(200);
    expect(store.inbound).toEqual(['SM100']);
  });

  test('bad signature -> 403 and nothing stored', async () => {
    const res = await post('/twilio', msg, { signWith: 'wrong-token' });
    expect(res.statusCode).toBe(403);
    expect(store.inbound).toEqual([]);
  });

  test('missing signature -> 403', async () => {
    const res = await post('/twilio', msg, { skipSig: true });
    expect(res.statusCode).toBe(403);
  });

  test('signed but malformed payload -> 400', async () => {
    const res = await post('/twilio', { Body: 'no sid or from' });
    expect(res.statusCode).toBe(400);
    expect(store.inbound).toEqual([]);
  });
});

describe('POST /twilio/status', () => {
  test('updates delivery status', async () => {
    const res = await post('/twilio/status', {
      MessageSid: 'SM9',
      MessageStatus: 'failed',
      ErrorCode: '63016',
    });
    expect(res.statusCode).toBe(204);
    expect(store.statuses).toEqual([['SM9', 'failed', '63016']]);
  });

  test('bad signature -> 403', async () => {
    const res = await post(
      '/twilio/status',
      { MessageSid: 'SM9', MessageStatus: 'sent' },
      { signWith: 'x' },
    );
    expect(res.statusCode).toBe(403);
    expect(store.statuses).toEqual([]);
  });
});

describe('worker', () => {
  const log = { info() {}, error() {}, warn() {}, debug() {} } as never;
  const job: ClaimedJob = {
    jobId: 'j1',
    messageId: 'm1',
    phoneE164: '+919811111111',
    attempts: 1,
  };

  test('returns false when the queue is empty', async () => {
    expect(await processNextJob(store, async () => {}, log)).toBe(false);
  });

  test('runs the handler and completes the job', async () => {
    store.queue.push(job);
    store.messages.set('m1', {
      id: 'm1',
      phoneE164: job.phoneE164,
      body: 'Hi',
      numMedia: 0,
      mediaJson: null,
    });
    const seen: string[] = [];
    expect(
      await processNextJob(
        store,
        async (m) => {
          seen.push(m.body ?? '');
        },
        log,
      ),
    ).toBe(true);
    expect(seen).toEqual(['Hi']);
    expect(store.completed).toEqual(['j1']);
  });

  test('handler error -> job failed with backoff info, not completed', async () => {
    store.queue.push(job);
    store.messages.set('m1', {
      id: 'm1',
      phoneE164: job.phoneE164,
      body: 'x',
      numMedia: 0,
      mediaJson: null,
    });
    await processNextJob(
      store,
      async () => {
        throw new Error('boom');
      },
      log,
    );
    expect(store.completed).toEqual([]);
    expect(store.failed).toEqual([
      { jobId: 'j1', attempts: 1, max: 3, error: 'boom' },
    ]);
  });

  test('message missing -> job completed, handler not called', async () => {
    store.queue.push(job);
    let called = false;
    await processNextJob(
      store,
      async () => {
        called = true;
      },
      log,
    );
    expect(called).toBe(false);
    expect(store.completed).toEqual(['j1']);
  });
});
