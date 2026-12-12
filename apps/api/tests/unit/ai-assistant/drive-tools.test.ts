import { beforeEach, describe, expect, test } from 'bun:test';
import { ConfirmationService } from '../../../src/modules/ai-assistant/actions/confirmation';
import type {
  PendingAction,
  PendingActionStore,
} from '../../../src/modules/ai-assistant/actions/types';
import { ToolRegistry } from '../../../src/modules/ai-assistant/tool-registry';
import {
  createDriveTools,
  searchTerms,
} from '../../../src/modules/ai-assistant/tools/drive-tools';
import { DriveService } from '../../../src/modules/drive/drive.service';
import { DriveLibraryService } from '../../../src/modules/drive/drive-library.service';
import { AttachmentHold } from '../../../src/modules/media/attachment-hold';
import { asProvider, FakeDriveStore, FakeProvider } from '../drive/fakes';

const ctx = {
  accountId: 'acc1',
  businessId: 'biz1',
  role: 'owner' as const,
  phoneE164: '+919811111111',
};
const other = { ...ctx, accountId: 'acc2', businessId: 'biz2' };

class MemStore implements PendingActionStore {
  actions: PendingAction[] = [];
  async create(input: Omit<PendingAction, 'id' | 'status' | 'result'>) {
    const a: PendingAction = {
      ...input,
      id: `a${this.actions.length + 1}`,
      status: 'pending',
    };
    this.actions.push(a);
    return a;
  }
  async findLatestPending() {
    return (
      [...this.actions].reverse().find((a) => a.status === 'pending') ?? null
    );
  }
  async claim(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (!a || a.status !== 'pending') return false;
    a.status = 'executing';
    return true;
  }
  async complete(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'done';
  }
  async fail(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'failed';
  }
  async cancel(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (a) a.status = 'cancelled';
  }
}

let drive: DriveService;
let library: DriveLibraryService;
let store: MemStore;
let hold: AttachmentHold;
let sentFiles: { phone: string; url: string; caption: string }[];
let registry: ToolRegistry;
let sendOk = true;

beforeEach(() => {
  const files = new FakeDriveStore();
  const provider = new FakeProvider();
  drive = new DriveService(files, asProvider(provider), {
    environment: 'test' as never,
    quotaBytes: 10_000,
  });
  library = new DriveLibraryService(files, asProvider(provider));
  store = new MemStore();
  hold = new AttachmentHold();
  sentFiles = [];
  sendOk = true;
  registry = new ToolRegistry(
    createDriveTools({
      drive,
      hold,
      store,
      uploadLink: (sc) => `https://x.test/upload/${sc.accountId}`,
      sendFile: async (phone, f) => {
        sentFiles.push({ phone, ...f });
        return sendOk;
      },
    }),
    { isLicensed: async () => true },
  );
});

const seed = (c = ctx, title = 'Sharma GST certificate', size = 100) =>
  drive.save(c, {
    bytes: new Uint8Array(size),
    mimeType: 'application/pdf',
    meta: {
      title,
      category: 'certificate',
      keywords: 'gst, sharma',
      extractedText: 'GSTIN 07ABCDE',
    },
  });

describe('searchTerms', () => {
  test('drops filler words in English and Hinglish', () => {
    expect(searchTerms('Sharma ka GST certificate bhejo')).toEqual([
      'sharma',
      'gst',
      'certificate',
    ]);
    expect(searchTerms('')).toEqual([]);
  });
});

describe('drive tools', () => {
  test('upload link is scoped to the caller and offered for any size', async () => {
    const r = await registry.execute('drive_upload_link', {}, ctx);
    expect(r.ok && JSON.stringify(r.result)).toContain(
      'https://x.test/upload/acc1',
    );
  });

  test('the model never gets account or business ids as parameters', () => {
    for (const d of registry.declarations()) {
      expect(JSON.stringify(d.parameters ?? {})).not.toMatch(
        /account_id|business_id/,
      );
    }
  });

  test('search finds by content and returns ids; nothing matched is stated', async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    const hit = await registry.execute(
      'drive_search',
      { query: 'GSTIN 07ABCDE' },
      ctx,
    );
    expect(hit.ok && JSON.stringify(hit.result)).toContain(s.file.id);
    const none = await registry.execute(
      'drive_search',
      { query: 'electricity' },
      ctx,
    );
    expect(none.ok && (none.result as { files: unknown[] }).files).toEqual([]);
  });

  test('another business never sees or receives the file', async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    const r = await registry.execute(
      'drive_search',
      { query: 'sharma' },
      other,
    );
    expect(r.ok && (r.result as { files: unknown[] }).files).toEqual([]);
    const sent = await registry.execute(
      'drive_send_file',
      { file_id: s.file.id },
      other,
    );
    expect(sent.ok).toBe(false);
    expect(sentFiles).toHaveLength(0);
  });

  test("send delivers a short-lived signed link to the owner's own number", async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    const r = await registry.execute(
      'drive_send_file',
      { file_id: s.file.id },
      ctx,
    );
    expect(r.ok).toBe(true);
    expect(sentFiles[0]?.phone).toBe(ctx.phoneE164);
    expect(sentFiles[0]?.url).toContain('ttl=600');
  });

  test('a WhatsApp send failure is reported, not claimed as sent', async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    sendOk = false;
    const r = await registry.execute(
      'drive_send_file',
      { file_id: s.file.id },
      ctx,
    );
    expect(r.ok).toBe(false);
  });

  test('usage reports used and free space', async () => {
    await seed(ctx, 'A', 2500);
    const r = await registry.execute('drive_usage', {}, ctx);
    expect(r.ok && r.result).toMatchObject({
      used: '2.4 KB',
      files: 1,
      percent_used: 25,
    });
  });

  test('save_attachment_to_drive stores the held file once and enforces the quota', async () => {
    hold.set(ctx.phoneE164, [
      {
        bytes: new Uint8Array(500),
        mimeType: 'image/jpeg',
        analysis: null,
        fallbackTitle: 'Photo',
        originalName: null,
      },
    ]);
    const r = await registry.execute('save_attachment_to_drive', {}, ctx);
    expect(r.ok && JSON.stringify(r.result)).toContain('Saved to your Drive');
    const again = await registry.execute('save_attachment_to_drive', {}, ctx);
    expect(again.ok).toBe(false); // nothing waiting any more

    hold.set(ctx.phoneE164, [
      {
        bytes: new Uint8Array(20_000),
        mimeType: 'image/jpeg',
        analysis: null,
        fallbackTitle: 'Big',
        originalName: null,
      },
    ]);
    const full = await registry.execute('save_attachment_to_drive', {}, ctx);
    expect(full.ok && JSON.stringify(full.result)).toContain('Drive is full');
  });

  test('delete only prepares: nothing is removed until the owner confirms', async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    const prepared = await registry.execute(
      'propose_delete_drive_file',
      { file_id: s.file.id },
      ctx,
    );
    expect(prepared.ok).toBe(true);
    expect(store.actions[0]?.kind).toBe('delete_drive_file');
    expect(store.actions[0]?.previewText).toContain(
      'It moves to Trash and is removed for good after 30 days.',
    );
    expect(await drive.get(ctx, s.file.id)).not.toBeNull();

    const confirm = new ConfirmationService(
      store,
      {} as never,
      undefined,
      library,
    );
    const before = (await drive.usage('acc1')).usedBytes;
    const cancelled = await confirm.handle(ctx.phoneE164, '3');
    expect(cancelled?.kind).toBe('cancelled');
    expect(await drive.get(ctx, s.file.id)).not.toBeNull();

    await registry.execute(
      'propose_delete_drive_file',
      { file_id: s.file.id },
      ctx,
    );
    const done = await confirm.handle(ctx.phoneE164, '1');
    expect(done?.reply).toContain('to Trash in your Drive.');
    expect(await drive.get(ctx, s.file.id)).toBeNull();
    const [kept] = (await library.tree(ctx)).files;
    expect(kept?.trashedAt).not.toBeNull();
    expect((await drive.usage('acc1')).usedBytes).toBe(before);
  });

  test("cannot prepare deleting another business's file", async () => {
    const s = await seed();
    if (!s.ok) throw new Error('seed');
    const r = await registry.execute(
      'propose_delete_drive_file',
      { file_id: s.file.id },
      other,
    );
    expect(r.ok).toBe(false);
    expect(store.actions).toHaveLength(0);
  });
});
