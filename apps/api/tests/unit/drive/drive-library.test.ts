import { beforeEach, describe, expect, test } from 'bun:test';
import { DriveService } from '../../../src/modules/drive/drive.service';
import { DriveLibraryService } from '../../../src/modules/drive/drive-library.service';
import { asProvider, FakeDriveStore, FakeProvider } from './fakes';

const scope = { accountId: 'acc1', businessId: 'biz1' };
const other = { accountId: 'acc2', businessId: 'biz2' };
const none = { fileIds: [] as string[], folderIds: [] as string[] };

let store: FakeDriveStore;
let provider: FakeProvider;
let drive: DriveService;
let lib: DriveLibraryService;
let now: Date;

beforeEach(() => {
  store = new FakeDriveStore();
  provider = new FakeProvider();
  now = new Date('2026-12-12T00:00:00Z');
  drive = new DriveService(store, asProvider(provider), {
    environment: 'test' as never,
    quotaBytes: 10_000,
  });
  lib = new DriveLibraryService(store, asProvider(provider), () => now);
});

const folder = (name: string, parentId: string | null = null) =>
  lib.createFolder(scope, { name, parentId });

async function file(folderId: string | null = null, title = 'Doc') {
  const saved = await drive.save(scope, {
    bytes: new Uint8Array(10),
    mimeType: 'application/pdf',
    meta: { title },
  });
  if (!saved.ok) throw new Error('save failed');
  await store.patchFiles(scope, [saved.file.id], { folderId });
  return saved.file;
}

describe('folders', () => {
  test('a blank name is refused', async () => {
    await expect(folder('   ')).rejects.toMatchObject({
      code: 'DRIVE_INVALID_NAME',
    });
  });

  test('names are trimmed and limited to 120 characters', async () => {
    expect((await folder('  GST  ')).name).toBe('GST');
    await expect(folder('x'.repeat(121))).rejects.toMatchObject({
      code: 'DRIVE_INVALID_NAME',
    });
  });

  test('creating with the same id twice returns the same folder', async () => {
    const id = '11111111-1111-4111-8111-111111111111';
    await lib.createFolder(scope, { id, name: 'A', parentId: null });
    await lib.createFolder(scope, { id, name: 'A', parentId: null });
    expect((await lib.tree(scope)).folders).toHaveLength(1);
  });

  test('a folder cannot move into itself or a subfolder', async () => {
    const a = await folder('A');
    const b = await folder('B', a.id);
    for (const target of [a.id, b.id])
      await expect(
        lib.updateFolder(scope, a.id, { parentId: target }),
      ).rejects.toMatchObject({ code: 'DRIVE_INVALID_MOVE' });
  });

  test('files move between folders, and not into a trashed one', async () => {
    const a = await folder('A');
    const f = await file();
    expect(
      await lib.updateFile(scope, f.id, { folderId: a.id, starred: true }),
    ).toMatchObject({ folderId: a.id, starred: true });
    await lib.updateFile(scope, f.id, { folderId: null });
    await lib.trash(scope, { ...none, folderIds: [a.id] });
    await expect(
      lib.updateFile(scope, f.id, { folderId: a.id }),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });

  test('another business sees and changes nothing', async () => {
    const f = await file();
    expect(await lib.tree(other)).toEqual({ folders: [], files: [] });
    await expect(
      lib.updateFile(other, f.id, { title: 'x' }),
    ).rejects.toMatchObject({ code: 'NOT_FOUND' });
  });
});

describe('trash', () => {
  test('trashing a folder trashes its contents and restore brings them back', async () => {
    const a = await folder('A');
    const b = await folder('B', a.id);
    const f = await file(b.id);
    await lib.trash(scope, { ...none, folderIds: [a.id] });
    const t = await lib.tree(scope);
    expect([...t.folders, ...t.files].map((x) => x.trashRootId)).toEqual([
      a.id,
      a.id,
      a.id,
    ]);
    await lib.restore(scope, { ...none, folderIds: [a.id] });
    expect((await lib.tree(scope)).files[0]).toMatchObject({
      id: f.id,
      folderId: b.id,
      trashedAt: null,
    });
  });

  test('restore goes to My Drive when the parent is gone', async () => {
    const a = await folder('A');
    const f = await file(a.id);
    await lib.trash(scope, { ...none, fileIds: [f.id] });
    await lib.trash(scope, { ...none, folderIds: [a.id] });
    await lib.deleteForever(scope, { ...none, folderIds: [a.id] });
    await lib.restore(scope, { ...none, fileIds: [f.id] });
    expect((await lib.tree(scope)).files[0]?.folderId).toBeNull();
  });

  test('delete forever keeps an item that was trashed separately', async () => {
    const a = await folder('A');
    const separate = await file(a.id);
    await file(a.id);
    await lib.trash(scope, { ...none, fileIds: [separate.id] });
    await lib.trash(scope, { ...none, folderIds: [a.id] });
    expect(await lib.deleteForever(scope, { ...none, folderIds: [a.id] })).toBe(
      10,
    );
    const t = await lib.tree(scope);
    expect(t.folders).toEqual([]);
    expect(t.files.map((x) => x.id)).toEqual([separate.id]);
    expect(provider.objects.size).toBe(1);
  });

  test('delete forever ignores items that are not in Trash', async () => {
    const f = await file();
    expect(await lib.deleteForever(scope, { ...none, fileIds: [f.id] })).toBe(
      0,
    );
    expect((await lib.tree(scope)).files).toHaveLength(1);
  });

  test('empty trash frees everything in it', async () => {
    const f = await file();
    await file();
    await lib.trash(scope, { ...none, fileIds: [f.id] });
    expect(await lib.emptyTrash(scope)).toBe(10);
    expect((await lib.tree(scope)).files).toHaveLength(1);
  });

  test('purge removes only trash older than 30 days and its stored objects', async () => {
    const old = await file();
    const recent = await file();
    now = new Date('2026-11-11T00:00:00Z'); // 31 days before
    await lib.trash(scope, { ...none, fileIds: [old.id] });
    now = new Date('2026-11-13T00:00:00Z'); // 29 days before
    await lib.trash(scope, { ...none, fileIds: [recent.id] });
    now = new Date('2026-12-12T00:00:00Z');
    expect(await lib.purgeExpired()).toBe(1);
    expect(provider.objects.size).toBe(1);
    expect((await lib.tree(scope)).files.map((x) => x.id)).toEqual([recent.id]);
  });
});

describe('WhatsApp folder', () => {
  test('it is reused after rename and recreated after trash', async () => {
    const first = await lib.whatsAppFolderId(scope);
    await lib.updateFolder(scope, first, { name: 'Bills' });
    expect(await lib.whatsAppFolderId(scope)).toBe(first);
    await lib.trash(scope, { ...none, folderIds: [first] });
    expect(await lib.whatsAppFolderId(scope)).not.toBe(first);
  });

  test('restoring the old one while a new one exists does not duplicate the key', async () => {
    const first = await lib.whatsAppFolderId(scope);
    await lib.trash(scope, { ...none, folderIds: [first] });
    await lib.whatsAppFolderId(scope);
    await lib.restore(scope, { ...none, folderIds: [first] });
    const keyed = (await lib.tree(scope)).folders.filter(
      (f) => f.systemKey === 'whatsapp' && !f.trashedAt,
    );
    expect(keyed).toHaveLength(1);
  });
});

describe('restoring two WhatsApp folders at once', () => {
  test('keeps the key on only one of them', async () => {
    const first = await lib.whatsAppFolderId(scope);
    await lib.trash(scope, { ...none, folderIds: [first] });
    const second = await lib.whatsAppFolderId(scope);
    await lib.trash(scope, { ...none, folderIds: [second] });
    await lib.restore(scope, { ...none, folderIds: [first, second] });
    const folders = (await lib.tree(scope)).folders;
    expect(folders.filter((f) => !f.trashedAt)).toHaveLength(2);
    expect(folders.filter((f) => f.systemKey === 'whatsapp')).toHaveLength(1);
  });
});
