import type {
  DriveFile,
  DriveFilePatch,
  DriveFolder,
  DriveFolderPatch,
  DriveLibraryStore,
  DriveScope,
  DriveSearchFilter,
  DriveStore,
  ReserveInput,
} from '../../../src/modules/drive/drive.types';
import type { StorageProvider } from '../../../src/providers/storage';

type Row = DriveFile & {
  status: 'uploading' | 'ready';
  keywords: string;
  text: string;
  deleted: boolean;
};

/** In-memory Drive store with the same rules as the SQL one (quota, scope, soft delete). */
export class FakeDriveStore implements DriveStore, DriveLibraryStore {
  rows: Row[] = [];
  folders: DriveFolder[] = [];
  private queue: Promise<unknown> = Promise.resolve();
  async reserve(i: ReserveInput) {
    // Yield so concurrent callers interleave, like real requests.
    await Promise.resolve();
    const used = this.live(i.accountId).reduce((n, r) => n + r.fileSize, 0);
    if (used + i.fileSize > i.quotaBytes)
      return { ok: false as const, usedBytes: used };
    this.rows.push({
      id: i.id,
      accountId: i.accountId,
      businessId: i.businessId,
      storageKey: i.storageKey,
      title: i.meta.title,
      category: i.meta.category,
      summary: i.meta.summary,
      mimeType: i.mimeType,
      fileSize: i.fileSize,
      docDate: i.meta.docDate,
      createdAt: new Date(),
      folderId: i.folderId,
      starred: false,
      updatedAt: new Date(),
      trashedAt: null,
      trashRootId: null,
      status: 'uploading',
      keywords: i.meta.keywords,
      text: i.meta.extractedText,
      deleted: false,
    });
    return { ok: true as const };
  }
  private live(accountId: string) {
    return this.rows.filter((r) => r.accountId === accountId && !r.deleted);
  }
  async markReady(id: string) {
    const r = this.rows.find((x) => x.id === id);
    if (r) r.status = 'ready';
  }
  async updateMeta(
    id: string,
    meta: {
      title?: string;
      summary?: string;
      keywords?: string;
      extractedText?: string;
      category?: string;
    },
  ) {
    const r = this.rows.find((x) => x.id === id);
    if (r)
      Object.assign(r, {
        // As in the database, a field left out is left alone.
        title: meta.title ?? r.title,
        summary: meta.summary,
        keywords: meta.keywords,
        text: meta.extractedText,
        category: meta.category,
      });
  }
  async release(id: string) {
    this.rows = this.rows.filter((r) => r.id !== id);
  }
  async usedBytes(accountId: string) {
    return this.live(accountId).reduce((n, r) => n + r.fileSize, 0);
  }
  async count(accountId: string) {
    return this.live(accountId).filter(
      (r) => r.status === 'ready' && !r.trashedAt,
    ).length;
  }
  async search(scope: DriveScope, f: DriveSearchFilter) {
    return this.rows
      .filter(
        (r) =>
          r.accountId === scope.accountId &&
          r.businessId === scope.businessId &&
          r.status === 'ready' &&
          !r.deleted &&
          !r.trashedAt &&
          (!f.terms.length ||
            f.terms.some((t) =>
              `${r.title} ${r.category} ${r.summary} ${r.keywords} ${r.text}`
                .toLowerCase()
                .includes(t),
            )),
      )
      .slice(0, f.limit);
  }
  async get(scope: DriveScope, id: string) {
    return (
      this.rows.find(
        (r) =>
          r.id === id &&
          r.accountId === scope.accountId &&
          r.businessId === scope.businessId &&
          r.status === 'ready' &&
          !r.deleted &&
          !r.trashedAt,
      ) ?? null
    );
  }
  async details(scope: DriveScope, id: string) {
    const r = await this.get(scope, id);
    if (!r) return null;
    const row = r as Row;
    return {
      meta: {
        title: row.title,
        category: row.category,
        summary: row.summary,
        keywords: row.keywords,
        extractedText: row.text,
        docDate: row.docDate,
      },
      checksum: 'sum',
    };
  }
  async settleFolder(scope: DriveScope, id: string) {
    const r = this.rows.find((x) => x.id === id);
    if (
      r?.folderId &&
      !this.folders.some(
        (f) => f.id === r.folderId && this.inScope(f, scope) && !f.trashedAt,
      )
    )
      r.folderId = null;
  }
  async remove(scope: DriveScope, id: string) {
    const r = await this.get(scope, id);
    if (r) r.deleted = true;
    return r;
  }

  withLock<T>(
    _accountId: string,
    work: (tx: DriveLibraryStore) => Promise<T>,
  ): Promise<T> {
    const run = this.queue.then(() => work(this));
    this.queue = run.catch(() => {});
    return run;
  }
  private inScope(x: DriveScope, scope: DriveScope) {
    return x.accountId === scope.accountId && x.businessId === scope.businessId;
  }
  async listFolders(scope: DriveScope) {
    return this.folders
      .filter((f) => this.inScope(f, scope))
      .map((f) => ({ ...f }));
  }
  async listFiles(scope: DriveScope) {
    return this.rows
      .filter(
        (r) => this.inScope(r, scope) && r.status === 'ready' && !r.deleted,
      )
      .map((r) => ({ ...r }));
  }
  async insertFolder(
    scope: DriveScope,
    folder: {
      id: string;
      parentId: string | null;
      name: string;
      systemKey: string | null;
    },
  ) {
    const row: DriveFolder = {
      ...scope,
      ...folder,
      color: null,
      starred: false,
      createdAt: new Date(),
      updatedAt: new Date(),
      trashedAt: null,
      trashRootId: null,
    };
    this.folders.push(row);
    return { ...row };
  }
  async patchFolders(
    scope: DriveScope,
    ids: string[],
    patch: DriveFolderPatch,
  ) {
    for (const f of this.folders)
      if (this.inScope(f, scope) && ids.includes(f.id))
        Object.assign(f, patch, { updatedAt: new Date() });
  }
  async patchFiles(scope: DriveScope, ids: string[], patch: DriveFilePatch) {
    for (const r of this.rows)
      if (this.inScope(r, scope) && ids.includes(r.id) && !r.deleted)
        Object.assign(r, patch, { updatedAt: new Date() });
  }
  async deleteFolders(scope: DriveScope, ids: string[]) {
    this.folders = this.folders.filter(
      (f) => !(this.inScope(f, scope) && ids.includes(f.id)),
    );
  }
  async deleteFiles(scope: DriveScope, ids: string[]) {
    const gone = this.rows.filter(
      (r) => this.inScope(r, scope) && ids.includes(r.id) && !r.deleted,
    );
    for (const r of gone) r.deleted = true;
    return gone;
  }
  async listExpiredTrash(before: Date) {
    const seen = new Map<string, DriveScope>();
    for (const x of [...this.rows.filter((r) => !r.deleted), ...this.folders]) {
      if (x.trashedAt && x.trashedAt < before)
        seen.set(`${x.accountId}:${x.businessId}`, {
          accountId: x.accountId,
          businessId: x.businessId,
        });
    }
    return [...seen.values()];
  }
}

export class FakeProvider {
  readonly name = 'fake';
  readonly bucket = 'b';
  objects = new Map<string, number>();
  failPut = false;
  async putObject(p: { key: string; body: Uint8Array }) {
    if (this.failPut) throw new Error('s3 down');
    this.objects.set(p.key, p.body.byteLength);
    return { contentLength: p.body.byteLength };
  }
  async delete(key: string) {
    this.objects.delete(key);
  }
  async putStream(p: { key: string; body: AsyncIterable<Uint8Array> }) {
    if (this.failPut) throw new Error('s3 down');
    let n = 0;
    for await (const c of p.body) n += c.byteLength;
    this.objects.set(p.key, n);
    return { contentLength: n };
  }
  async copy(p: { sourceKey: string; destinationKey: string }) {
    if (this.failPut) throw new Error('s3 down');
    this.objects.set(p.destinationKey, this.objects.get(p.sourceKey) ?? 0);
  }
  async getObject(key: string) {
    return {
      body: Buffer.alloc(this.objects.get(key) ?? 0),
      contentLength: this.objects.get(key) ?? 0,
    };
  }
  async createDownloadUrl(p: { key: string; expiresInSeconds: number }) {
    return {
      url: `https://signed.example/${p.key}?ttl=${p.expiresInSeconds}`,
      expiresAt: new Date(Date.now() + p.expiresInSeconds * 1000),
    };
  }
}

export const asProvider = (p: FakeProvider) => p as unknown as StorageProvider;
