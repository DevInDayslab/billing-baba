import { describe, expect, test } from 'bun:test';
import { DriveService } from '../../../src/modules/drive/drive.service';
import {
  DRIVE_QUOTA_BYTES,
  formatBytes,
} from '../../../src/modules/drive/drive.types';
import { DriveLibraryService } from '../../../src/modules/drive/drive-library.service';
import { saveHeldToDrive } from '../../../src/modules/media/save-held';
import { asProvider, FakeDriveStore, FakeProvider } from './fakes';

const A = { accountId: 'acc1', businessId: 'biz1' };
const bytes = (n: number) => new Uint8Array(n).fill(1);

function setup(quotaBytes = 1000) {
  const store = new FakeDriveStore();
  const provider = new FakeProvider();
  const drive = new DriveService(store, asProvider(provider), {
    environment: 'test' as never,
    quotaBytes,
  });
  return { store, provider, drive };
}
const file = (n: number, title = 'Doc') => ({
  bytes: bytes(n),
  mimeType: 'application/pdf',
  meta: { title, category: 'invoice' },
});

describe('quota (2 GB hard limit)', () => {
  test('the default quota is exactly 2 GB', () => {
    expect(DRIVE_QUOTA_BYTES).toBe(2147483648);
    expect(formatBytes(DRIVE_QUOTA_BYTES)).toBe('2.00 GB');
  });

  test('a file that fits is stored privately under the business', async () => {
    const { drive, provider } = setup();
    const r = await drive.save(A, file(100));
    expect(r.ok).toBe(true);
    const key = [...provider.objects.keys()][0] ?? '';
    expect(key).toContain('businesses/biz1/documents/drive/');
    expect(key.endsWith('.pdf')).toBe(true);
  });

  test('exactly filling the quota is allowed, one byte more is refused', async () => {
    const { drive, provider } = setup(1000);
    expect((await drive.save(A, file(600))).ok).toBe(true);
    const full = await drive.save(A, file(400));
    expect(full.ok).toBe(true);
    const over = await drive.save(A, file(1));
    expect(over.ok).toBe(false);
    if (!over.ok) {
      expect(over.reason).toBe('quota');
      expect(over.usage?.freeBytes).toBe(0);
    }
    expect(provider.objects.size).toBe(2); // the refused file was never uploaded
  });

  test('warns at 90% and not before', async () => {
    const { drive } = setup(1000);
    const a = await drive.save(A, file(800));
    expect(a.ok && a.warning).toBeNull();
    const b = await drive.save(A, file(100));
    expect(b.ok && b.warning).toContain('90%');
  });

  test('concurrent uploads can never exceed the quota', async () => {
    const { drive, store } = setup(1000);
    const results = await Promise.all(
      Array.from({ length: 20 }, () => drive.save(A, file(100))),
    );
    expect(results.filter((r) => r.ok)).toHaveLength(10);
    expect(await store.usedBytes('acc1')).toBe(1000);
  });

  test('quota is per account: another account is unaffected', async () => {
    const { drive } = setup(1000);
    await drive.save(A, file(1000));
    expect(
      (await drive.save({ accountId: 'acc2', businessId: 'bizX' }, file(500)))
        .ok,
    ).toBe(true);
  });

  test('a failed upload gives the reserved space back', async () => {
    const { drive, provider, store } = setup(1000);
    provider.failPut = true;
    const r = await drive.save(A, file(900));
    expect(r.ok === false && r.reason).toBe('storage');
    expect(await store.usedBytes('acc1')).toBe(0);
    provider.failPut = false;
    expect((await drive.save(A, file(900))).ok).toBe(true);
  });

  test('deleting frees the space at once and removes the object', async () => {
    const { drive, provider } = setup(1000);
    const r = await drive.save(A, file(1000));
    if (!r.ok) throw new Error('expected save');
    expect((await drive.save(A, file(1))).ok).toBe(false);
    const removed = await drive.remove(A, r.file.id);
    expect(removed?.fileSize).toBe(1000);
    expect(provider.objects.size).toBe(0);
    expect((await drive.usage('acc1')).usedBytes).toBe(0);
    expect((await drive.save(A, file(1000))).ok).toBe(true);
  });
});

describe('validation and isolation', () => {
  test('rejects empty and program files; big files are limited only by the quota', async () => {
    const { drive } = setup(DRIVE_QUOTA_BYTES);
    expect((await drive.save(A, file(0))).ok).toBe(false);
    expect((await drive.save(A, file(20 * 1024 * 1024))).ok).toBe(true);
    const exe = await drive.save(A, {
      ...file(10),
      mimeType: 'application/x-msdownload',
    });
    expect(exe.ok === false && exe.reason).toBe('blocked_type');
  });

  test("a signed link is only given for the owner's own business", async () => {
    const { drive } = setup();
    const r = await drive.save(A, file(10));
    if (!r.ok) throw new Error('expected save');
    const link = await drive.downloadLink(A, r.file.id);
    expect(link?.url).toContain('ttl=600');
    expect(
      await drive.downloadLink(
        { accountId: 'acc1', businessId: 'other' },
        r.file.id,
      ),
    ).toBeNull();
    expect(
      await drive.downloadLink(
        { accountId: 'acc9', businessId: 'biz1' },
        r.file.id,
      ),
    ).toBeNull();
    expect(
      await drive.get({ accountId: 'acc9', businessId: 'biz1' }, r.file.id),
    ).toBeNull();
  });

  test('titles and text are length-capped', async () => {
    const { drive, store } = setup();
    await drive.save(A, {
      ...file(10),
      meta: { title: 'x'.repeat(500), extractedText: 'y'.repeat(50000) },
    });
    expect(store.rows[0]?.title.length).toBe(120);
    expect(store.rows[0]?.text.length).toBe(8000);
  });
});

async function* chunks(sizes: number[]) {
  for (const n of sizes) yield new Uint8Array(n).fill(2);
}

describe('saveStream (any size, web upload link)', () => {
  const up = (n: number, declared = n) => ({
    body: chunks([n]),
    declaredSize: declared,
    mimeType: 'video/mp4',
    originalName: 'Site walkthrough.mp4',
  });

  test('stores a file far bigger than WhatsApp allows, titled from its name', async () => {
    const { drive, provider, store } = setup(DRIVE_QUOTA_BYTES);
    const big = 200 * 1024 * 1024;
    const r = await drive.saveStream(A, {
      body: chunks([big / 2, big / 2]),
      declaredSize: big,
      mimeType: 'video/mp4',
      originalName: 'Site walkthrough.mp4',
    });
    expect(r.ok).toBe(true);
    expect(store.rows[0]?.title).toBe('Site walkthrough');
    expect([...provider.objects.values()][0]).toBe(big);
  });

  test('refuses a file that would pass the quota before uploading anything', async () => {
    const { drive, provider } = setup(1000);
    const r = await drive.saveStream(A, up(10, 2000));
    expect(r.ok === false && r.reason).toBe('quota');
    expect(provider.objects.size).toBe(0);
  });

  test('a stream bigger or smaller than declared is rejected and the space freed', async () => {
    const { drive, provider, store } = setup(1000);
    expect((await drive.saveStream(A, up(600, 500))).ok).toBe(false);
    expect((await drive.saveStream(A, up(400, 500))).ok).toBe(false);
    expect(provider.objects.size).toBe(0);
    expect(await store.usedBytes('acc1')).toBe(0);
    expect((await drive.saveStream(A, up(1000))).ok).toBe(true);
  });
});

describe('trash', () => {
  test('a trashed file is hidden from search and get but still uses space', async () => {
    const { drive, store } = setup();
    const saved = await drive.save(A, file(100, 'bill'));
    if (!saved.ok) throw new Error('save failed');
    await store.patchFiles(A, [saved.file.id], {
      trashedAt: new Date(),
      trashRootId: saved.file.id,
    });
    expect(await drive.search(A, { terms: [], limit: 10 })).toEqual([]);
    expect(await drive.get(A, saved.file.id)).toBeNull();
    expect(await drive.usage(A.accountId)).toMatchObject({
      usedBytes: 100,
      files: 0,
    });
  });
});

describe('folders', () => {
  function withLibrary(
    quotaBytes = 1000,
    enrich?: () => Promise<{ title: string; summary: string }>,
  ) {
    const store = new FakeDriveStore();
    const provider = new FakeProvider();
    const lib = new DriveLibraryService(store, asProvider(provider));
    const drive = new DriveService(store, asProvider(provider), {
      environment: 'test' as never,
      quotaBytes,
      library: lib,
      enrich,
    });
    return { store, provider, lib, drive };
  }
  const stream = (
    name: string,
    body: AsyncIterable<Uint8Array> = (async function* () {
      yield bytes(10);
    })(),
  ) => ({
    body,
    declaredSize: 10,
    mimeType: 'application/pdf',
    originalName: name,
  });
  const ai = async () => ({ title: 'AI title', summary: 'gst return' });

  test('held WhatsApp files go into the WhatsApp folder', async () => {
    const { drive, lib } = withLibrary();
    await saveHeldToDrive(drive, A, [
      {
        bytes: bytes(10),
        mimeType: 'application/pdf',
        originalName: 'a.pdf',
        fallbackTitle: 'a',
      } as never,
    ]);
    const [saved] = (await lib.tree(A)).files;
    expect(saved?.folderId).toBe(await lib.whatsAppFolderId(A));
  });

  test('an app upload keeps its file name as the title', async () => {
    const { drive, lib } = withLibrary(1000, ai);
    const a = await lib.createFolder(A, { name: 'A', parentId: null });
    const r = await drive.saveStream(A, {
      ...stream('rent.pdf'),
      destination: { folderId: a.id },
    });
    expect(r.ok && r.file).toMatchObject({ title: 'rent', folderId: a.id });
    expect(await drive.search(A, { terms: ['gst'], limit: 5 })).toHaveLength(1);
  });

  test('a WhatsApp upload link gets the read title and the WhatsApp folder', async () => {
    const { drive, lib } = withLibrary(1000, ai);
    const r = await drive.saveStream(A, {
      ...stream('IMG_1.pdf'),
      destination: 'whatsapp',
    });
    expect(r.ok && r.file).toMatchObject({
      title: 'AI title',
      folderId: await lib.whatsAppFolderId(A),
    });
  });

  test('a folder trashed during the upload leaves the file in My Drive', async () => {
    const { drive, lib } = withLibrary();
    const a = await lib.createFolder(A, { name: 'A', parentId: null });
    const body = (async function* () {
      await lib.trash(A, { fileIds: [], folderIds: [a.id] });
      yield bytes(10);
    })();
    const r = await drive.saveStream(A, {
      ...stream('x.pdf', body),
      destination: { folderId: a.id },
    });
    expect(r.ok && r.file.folderId).toBeNull();
  });

  test('an upload into an unknown folder goes to My Drive', async () => {
    const { drive } = withLibrary();
    const r = await drive.saveStream(A, {
      ...stream('x.pdf'),
      destination: { folderId: '11111111-1111-4111-8111-111111111111' },
    });
    expect(r.ok && r.file.folderId).toBeNull();
  });

  test('copy duplicates the object, keeps the folder and counts the space', async () => {
    const { drive, lib, provider } = withLibrary(1000, ai);
    const a = await lib.createFolder(A, { name: 'A', parentId: null });
    const r = await drive.saveStream(A, {
      ...stream('bill.pdf'),
      destination: { folderId: a.id },
    });
    if (!r.ok) throw new Error('upload failed');
    const copy = await drive.copy(A, r.file.id);
    expect(copy.ok && copy.file).toMatchObject({
      title: 'Copy of bill',
      folderId: a.id,
    });
    expect(provider.objects.size).toBe(2);
    expect((await drive.usage(A.accountId)).usedBytes).toBe(20);
    expect(await drive.search(A, { terms: ['gst'], limit: 5 })).toHaveLength(2);
  });

  test('a copy that does not fit is refused, and a missing file is not found', async () => {
    const { drive, provider } = withLibrary(15);
    const r = await drive.saveStream(A, stream('bill.pdf'));
    if (!r.ok) throw new Error('upload failed');
    expect(await drive.copy(A, r.file.id)).toMatchObject({ reason: 'quota' });
    expect(provider.objects.size).toBe(1);
    expect(await drive.copy(A, 'nope')).toEqual({
      ok: false,
      reason: 'not_found',
    });
  });
});

describe('programs', () => {
  test('are refused by their name even when sent as a plain file', async () => {
    const { drive, provider } = setup();
    for (const name of ['setup.exe', 'App.APK', 'run.bat', 'x.sh']) {
      const r = await drive.saveStream(A, {
        body: (async function* () {
          yield bytes(10);
        })(),
        declaredSize: 10,
        mimeType: 'application/octet-stream',
        originalName: name,
      });
      expect([name, r.ok ? 'saved' : r.reason]).toEqual([name, 'blocked_type']);
    }
    expect(provider.objects.size).toBe(0);
  });
});

describe('upload speed and safety', () => {
  const upload = (extra: object = {}) => ({
    body: (async function* () {
      yield bytes(10);
    })(),
    declaredSize: 10,
    mimeType: 'application/pdf',
    originalName: 'bill.pdf',
    ...extra,
  });
  function slowAi() {
    const store = new FakeDriveStore();
    const provider = new FakeProvider();
    let release = () => {};
    const gate = new Promise<void>((done) => {
      release = done;
    });
    const drive = new DriveService(store, asProvider(provider), {
      environment: 'test' as never,
      quotaBytes: 1000,
      enrich: async () => {
        await gate;
        return { title: 'AI title', summary: 'gst return' };
      },
    });
    return { store, provider, drive, release };
  }

  test('an app upload does not wait for the file to be read', async () => {
    const { drive, store, release } = slowAi();
    const r = await drive.saveStream(A, upload());
    expect(r.ok).toBe(true);
    const row = store.rows[0];
    if (!row) throw new Error('no row');
    row.title = 'Renamed meanwhile';
    release();
    await drive.settled();
    expect(row.summary).toBe('gst return');
    expect(row.title).toBe('Renamed meanwhile');
  });

  test('sending the same upload again stores it once', async () => {
    const { drive, store, provider } = setup();
    const id = '4f9c1e0a-1111-4222-8333-944444444444';
    const first = await drive.saveStream(A, upload({ id }));
    const again = await drive.saveStream(A, upload({ id }));
    expect(first.ok && again.ok && again.file.id).toBe(id);
    expect(store.rows).toHaveLength(1);
    expect(provider.objects.size).toBe(1);
  });
});
