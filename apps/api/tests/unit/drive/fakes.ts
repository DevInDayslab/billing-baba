import type {
  DriveFile,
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
export class FakeDriveStore implements DriveStore {
  rows: Row[] = [];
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
      title: string;
      summary: string;
      keywords: string;
      extractedText: string;
      category: string;
    },
  ) {
    const r = this.rows.find((x) => x.id === id);
    if (r)
      Object.assign(r, {
        title: meta.title,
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
    return this.live(accountId).filter((r) => r.status === 'ready').length;
  }
  async search(scope: DriveScope, f: DriveSearchFilter) {
    return this.rows
      .filter(
        (r) =>
          r.accountId === scope.accountId &&
          r.businessId === scope.businessId &&
          r.status === 'ready' &&
          !r.deleted &&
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
          !r.deleted,
      ) ?? null
    );
  }
  async remove(scope: DriveScope, id: string) {
    const r = await this.get(scope, id);
    if (r) r.deleted = true;
    return r;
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
