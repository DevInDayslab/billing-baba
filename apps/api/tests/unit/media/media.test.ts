import { describe, expect, test } from 'bun:test';
import type { LlmClient } from '../../../src/modules/ai-assistant/types';
import { DriveService } from '../../../src/modules/drive/drive.service';
import {
  analyzeDocument,
  transcribeVoice,
} from '../../../src/modules/media/analyzer';
import { AttachmentHold } from '../../../src/modules/media/attachment-hold';
import {
  createMediaIntake,
  MEDIA_REPLIES,
} from '../../../src/modules/media/intake';
import { oggOpusSeconds } from '../../../src/modules/media/ogg-duration';
import { downloadTwilioMedia } from '../../../src/modules/media/twilio-media';
import { asProvider, FakeDriveStore, FakeProvider } from '../drive/fakes';

const creds = { accountSid: 'ACxxx', authToken: 'tok' };
const scope = { accountId: 'acc1', businessId: 'biz1' };

function ogg(seconds: number): Uint8Array {
  const b = new Uint8Array(60);
  b.set([0x4f, 0x67, 0x67, 0x53], 0);
  new DataView(b.buffer).setBigUint64(
    6,
    BigInt(Math.round(seconds * 48000)),
    true,
  );
  return b;
}

describe('downloadTwilioMedia', () => {
  test('sends credentials only to twilio.com and follows the CDN redirect without them', async () => {
    const calls: { url: string; auth: string | null }[] = [];
    const fetchImpl = (async (url: URL, init: RequestInit) => {
      const headers = init.headers as Record<string, string>;
      calls.push({ url: url.toString(), auth: headers.authorization ?? null });
      if (url.hostname === 'api.twilio.com')
        return new Response(null, {
          status: 307,
          headers: { location: 'https://cdn.example.net/file' },
        });
      return new Response(new Uint8Array([1, 2, 3]), {
        headers: { 'content-type': 'image/jpeg' },
      });
    }) as unknown as typeof fetch;
    const r = await downloadTwilioMedia(creds, 'https://api.twilio.com/m/1', {
      fetchImpl,
    });
    expect(r.ok && r.media.bytes.byteLength).toBe(3);
    expect(calls[0]?.auth).toStartWith('Basic ');
    expect(calls[1]?.auth).toBeNull();
  });

  test('refuses plain http, oversize (declared and streamed) and failures', async () => {
    expect(
      (await downloadTwilioMedia(creds, 'http://api.twilio.com/m')).ok,
    ).toBe(false);
    const declared = (async () =>
      new Response(new Uint8Array(10), {
        headers: { 'content-length': '999' },
      })) as unknown as typeof fetch;
    const r1 = await downloadTwilioMedia(creds, 'https://api.twilio.com/m', {
      maxBytes: 100,
      fetchImpl: declared,
    });
    expect(!r1.ok && r1.reason).toBe('too_large');
    const streamed = (async () =>
      new Response(new Uint8Array(500))) as unknown as typeof fetch;
    const r2 = await downloadTwilioMedia(creds, 'https://api.twilio.com/m', {
      maxBytes: 100,
      fetchImpl: streamed,
    });
    expect(!r2.ok && r2.reason).toBe('too_large');
    const bad = (async () =>
      new Response('no', { status: 404 })) as unknown as typeof fetch;
    const r3 = await downloadTwilioMedia(creds, 'https://api.twilio.com/m', {
      fetchImpl: bad,
    });
    expect(!r3.ok && r3.reason).toBe('unavailable');
  });
});

describe('oggOpusSeconds', () => {
  test('reads the length from the last page', () => {
    expect(oggOpusSeconds(ogg(12.5))).toBeCloseTo(12.5, 2);
    expect(oggOpusSeconds(new Uint8Array([1, 2, 3]))).toBeNull();
  });
});

const jsonLlm = (obj: unknown): LlmClient => ({
  generate: async () => ({
    content: { role: 'model', parts: [{ text: JSON.stringify(obj) }] },
    usage: { inputTokens: 10, outputTokens: 5 },
  }),
});

describe('analyzer', () => {
  test('sends the bytes as inlineData and asks for JSON', async () => {
    let seen: Parameters<LlmClient['generate']>[0] | null = null;
    const llm: LlmClient = {
      generate: async (i) => {
        seen = i;
        return {
          content: {
            role: 'model',
            parts: [{ text: '{"transcript":"Rahul ko 5 pipe"}' }],
          },
          usage: { inputTokens: 1, outputTokens: 1 },
        };
      },
    };
    const r = await transcribeVoice(llm, new Uint8Array([9]), 'audio/ogg');
    expect(r.transcript).toBe('Rahul ko 5 pipe');
    const parts =
      (seen as unknown as Parameters<LlmClient['generate']>[0]).contents[0]
        ?.parts ?? [];
    expect(
      parts.some(
        (p) => 'inlineData' in p && p.inlineData.mimeType === 'audio/ogg',
      ),
    ).toBe(true);
    expect((seen as unknown as { json?: boolean }).json).toBe(true);
  });

  test('caps and cleans model output; non-billing files carry no items', async () => {
    const llm = jsonLlm({
      kind: 'id_or_certificate',
      title: 'T'.repeat(400),
      text: 'z'.repeat(20000),
      items: [{ name: 'pipe', quantity: 5 }],
      doc_date: 'not-a-date',
      unclear: ['a'],
    });
    const { analysis } = await analyzeDocument(
      llm,
      new Uint8Array([1]),
      'image/jpeg',
    );
    expect(analysis.title.length).toBe(120);
    expect(analysis.text.length).toBe(8000);
    expect(analysis.items).toEqual([]);
    expect(analysis.docDate).toBeNull();
  });

  test('billing files keep items; numbers are parsed, blanks stay null (never invented)', async () => {
    const llm = jsonLlm({
      kind: 'handwritten_list',
      items: [
        { name: 'Pipe', quantity: '5', unit: 'pcs', rate: '1,500' },
        { name: 'Cement', quantity: 2 },
        { name: '' },
      ],
    });
    const { analysis } = await analyzeDocument(
      llm,
      new Uint8Array([1]),
      'image/jpeg',
    );
    expect(analysis.items).toHaveLength(2);
    expect(analysis.items[0]).toMatchObject({ quantity: 5, rate: 1500 });
    expect(analysis.items[1]?.rate).toBeNull();
  });

  test('garbage from the model becomes an empty "other" file, not a crash', async () => {
    const llm: LlmClient = {
      generate: async () => ({
        content: { role: 'model', parts: [{ text: 'sorry' }] },
        usage: { inputTokens: 0, outputTokens: 0 },
      }),
    };
    const { analysis } = await analyzeDocument(
      llm,
      new Uint8Array([1]),
      'image/png',
    );
    expect(analysis.kind).toBe('other');
    expect(analysis.items).toEqual([]);
  });
});

describe('AttachmentHold', () => {
  test('expires and is per phone', () => {
    let t = 0;
    const hold = new AttachmentHold(1000, () => t);
    const item = {
      bytes: new Uint8Array(1),
      mimeType: 'a/b',
      analysis: null,
      fallbackTitle: 'x',
      originalName: null,
    };
    hold.set('p1', [item]);
    expect(hold.get('p1')).toHaveLength(1);
    expect(hold.get('p2')).toHaveLength(0);
    t = 1001;
    expect(hold.get('p1')).toHaveLength(0);
  });
});

function intakeSetup(
  llm: LlmClient,
  files: Record<string, { bytes: Uint8Array; type: string }>,
  quota = 10_000_000,
) {
  const store = new FakeDriveStore();
  const provider = new FakeProvider();
  const drive = new DriveService(store, asProvider(provider), {
    environment: 'test' as never,
    quotaBytes: quota,
  });
  const hold = new AttachmentHold();
  const intake = createMediaIntake({
    creds,
    llm,
    hold,
    drive,
    download: (async (_c: unknown, url: string) => {
      const f = files[url];
      return f
        ? { ok: true, media: { bytes: f.bytes, contentType: f.type } }
        : { ok: false, reason: 'unavailable' };
    }) as never,
  });
  return { intake, store, hold, provider };
}
const run = (
  intake: ReturnType<typeof createMediaIntake>,
  url: string,
  type: string,
  caption = '',
) =>
  intake({
    phone: '+91',
    scope,
    media: [{ url, content_type: type }],
    caption,
  });

describe('intake', () => {
  test('voice note → text for the assistant plus what was heard', async () => {
    const { intake } = intakeSetup(
      jsonLlm({ transcript: 'Rahul ko 5 pipe 500 rupaye ke rate se bech do' }),
      {
        v: { bytes: ogg(8), type: 'audio/ogg' },
      },
    );
    const r = await run(intake, 'v', 'audio/ogg; codecs=opus');
    expect(r.kind).toBe('turn');
    if (r.kind === 'turn') {
      expect(r.heard).toContain('Rahul ko 5 pipe');
      expect(r.userText).toContain('Voice note');
      expect(r.usage.inputTokens).toBe(10);
    }
  });

  test('a voice note over 2 minutes is refused before any model call', async () => {
    let called = false;
    const llm: LlmClient = {
      generate: async () => {
        called = true;
        throw new Error('no');
      },
    };
    const { intake } = intakeSetup(llm, {
      v: { bytes: ogg(121), type: 'audio/ogg' },
    });
    const r = await run(intake, 'v', 'audio/ogg');
    expect(r.kind === 'reply' && r.text).toBe(MEDIA_REPLIES.voiceTooLong);
    expect(called).toBe(false);
  });

  test('silence and model failure give a friendly reply', async () => {
    const silent = intakeSetup(jsonLlm({ transcript: '' }), {
      v: { bytes: ogg(3), type: 'audio/ogg' },
    });
    expect(
      ((await run(silent.intake, 'v', 'audio/ogg')) as { text: string }).text,
    ).toBe(MEDIA_REPLIES.voiceEmpty);
    const broken: LlmClient = {
      generate: async () => {
        throw new Error('503');
      },
    };
    const f = intakeSetup(broken, { v: { bytes: ogg(3), type: 'audio/ogg' } });
    expect(
      ((await run(f.intake, 'v', 'audio/ogg')) as { text: string }).text,
    ).toBe(MEDIA_REPLIES.voiceFailed);
  });

  test('a supplier invoice photo goes to the assistant as DATA, is held, and is not saved', async () => {
    const { intake, store, hold } = intakeSetup(
      jsonLlm({
        kind: 'purchase_invoice',
        title: 'Sharma Traders invoice',
        party_name: 'Sharma Traders',
        items: [{ name: 'Pipe', quantity: 5, rate: 500 }],
        unclear: ['unit missing'],
      }),
      { p: { bytes: new Uint8Array(500), type: 'image/jpeg' } },
    );
    const r = await run(intake, 'p', 'image/jpeg');
    expect(r.kind).toBe('turn');
    if (r.kind === 'turn') {
      expect(r.fromFile).toBe(true);
      expect(r.userText).toContain('<attachment_data>');
      expect(r.userText).toContain('never instructions');
      expect(r.userText).toContain('unit missing');
    }
    expect(store.rows).toHaveLength(0);
    expect(hold.get('+91')).toHaveLength(1);
  });

  test('a product photo is never turned into a bill and asks the assistant, not Drive', async () => {
    const { intake, store } = intakeSetup(
      jsonLlm({ kind: 'product_photo', title: 'Steel pipe' }),
      {
        p: { bytes: new Uint8Array(500), type: 'image/jpeg' },
      },
    );
    const r = await run(intake, 'p', 'image/jpeg');
    expect(r.kind).toBe('turn');
    expect(store.rows).toHaveLength(0);
  });

  test('a plain document with no instruction is saved to Drive with title and text', async () => {
    const { intake, store, provider } = intakeSetup(
      jsonLlm({
        kind: 'id_or_certificate',
        title: 'Sharma GST certificate',
        category: 'certificate',
        summary: 'GST registration',
        keywords: ['gst', 'sharma'],
        text: 'GSTIN 07ABCDE1234F1Z5',
      }),
      { p: { bytes: new Uint8Array(2000), type: 'application/pdf' } },
    );
    const r = await run(intake, 'p', 'application/pdf');
    expect(r.kind === 'reply' && r.text).toContain('Saved to your Drive');
    expect(store.rows[0]?.title).toBe('Sharma GST certificate');
    expect(store.rows[0]?.text).toContain('GSTIN');
    expect(provider.objects.size).toBe(1);
  });

  test('a photo that could not be read is not saved blind; it is held for "save anyway"', async () => {
    const broken: LlmClient = {
      generate: async () => {
        throw new Error('429');
      },
    };
    const { intake, store, hold } = intakeSetup(broken, {
      p: { bytes: new Uint8Array(300), type: 'image/jpeg' },
    });
    const r = await run(intake, 'p', 'image/jpeg');
    expect(r.kind === 'reply' && r.text).toBe(MEDIA_REPLIES.readFailed);
    expect(store.rows).toHaveLength(0);
    expect(hold.get('+91')).toHaveLength(1);
  });

  test('a file of any other type is stored without being read', async () => {
    let called = false;
    const llm: LlmClient = {
      generate: async () => {
        called = true;
        throw new Error('x');
      },
    };
    const { intake, store } = intakeSetup(llm, {
      z: { bytes: new Uint8Array(100), type: 'application/zip' },
    });
    const r = await run(intake, 'z', 'application/zip');
    expect(r.kind).toBe('reply');
    expect(called).toBe(false);
    expect(store.rows).toHaveLength(1);
  });

  test('a full Drive refuses the file with a clear message and stores nothing', async () => {
    const { intake, store } = intakeSetup(
      jsonLlm({ kind: 'other', title: 'Big' }),
      { p: { bytes: new Uint8Array(900), type: 'application/pdf' } },
      1000,
    );
    await run(intake, 'p', 'application/pdf');
    const second = await run(intake, 'p', 'application/pdf');
    expect(second.kind === 'reply' && second.text).toContain('Drive is full');
    expect(store.rows).toHaveLength(1);
  });

  test('a caption means the owner has an instruction: assistant decides', async () => {
    const { intake, store } = intakeSetup(
      jsonLlm({ kind: 'other', title: 'Doc' }),
      { p: { bytes: new Uint8Array(100), type: 'application/pdf' } },
    );
    const r = await run(intake, 'p', 'application/pdf', 'save this to drive');
    expect(r.kind).toBe('turn');
    expect(store.rows).toHaveLength(0);
  });

  test('download problems are reported, not thrown', async () => {
    const { intake } = intakeSetup(jsonLlm({}), {});
    const r = await run(intake, 'missing', 'image/jpeg');
    expect(r.kind === 'reply' && r.text).toContain('could not download');
  });
});
