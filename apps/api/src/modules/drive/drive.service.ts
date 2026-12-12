import { createHash, randomUUID } from 'node:crypto';
import type { AppConfig } from '../../config/app_config';
import type { StorageProvider } from '../../providers/storage';
import { buildStoragePath } from '../storage/storage-path.builder';
import {
  DRIVE_MAX_TEXT_CHARS,
  DRIVE_QUOTA_BYTES,
  DRIVE_WARN_RATIO,
  type DriveFile,
  type DriveMeta,
  type DriveScope,
  type DriveSearchFilter,
  type DriveStore,
  type DriveUsage,
} from './drive.types';

/** Types that can run code on the owner's device: never stored. */
const BLOCKED_MIME =
  /^(application\/(x-msdownload|x-msdos-program|x-sh|x-bat|vnd\.android\.package-archive|x-apple-diskimage|java-archive)|text\/x-shellscript)$/i;

/** The same types by file name, for senders that only say "a file". */
const BLOCKED_NAME = /\.(exe|dll|msi|scr|bat|cmd|sh|apk|dmg|jar)$/i;

function isBlocked(mimeType: string, name?: string | null): boolean {
  return BLOCKED_MIME.test(mimeType) || BLOCKED_NAME.test(name?.trim() ?? '');
}

/** Files read by AI at once, so a bulk upload does not flood the model. */
const READS_AT_ONCE = 4;

/** Where a new file goes: a folder (null = My Drive) or the WhatsApp folder. */
export type DriveDestination = { folderId: string | null } | 'whatsapp';

export type SaveInput = {
  destination?: DriveDestination;
  bytes: Uint8Array;
  mimeType: string;
  originalName?: string | null;
  meta: Partial<DriveMeta> & { title: string };
};

export type SaveResult =
  | { ok: true; file: DriveFile; usage: DriveUsage; warning: string | null }
  | {
      ok: false;
      reason: 'too_large' | 'blocked_type' | 'quota' | 'storage';
      usage?: DriveUsage;
    };

const clip = (s: string | undefined, n: number) => (s ?? '').trim().slice(0, n);

export function extensionFor(mimeType: string, name?: string | null): string {
  const fromName = /\.([a-z0-9]{1,6})$/i.exec(name ?? '')?.[1]?.toLowerCase();
  if (fromName) return fromName;
  const map: Record<string, string> = {
    'application/pdf': 'pdf',
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'audio/ogg': 'ogg',
    'text/plain': 'txt',
    'text/csv': 'csv',
    'application/zip': 'zip',
    'application/msword': 'doc',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
      'docx',
    'application/vnd.ms-excel': 'xls',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
  };
  return map[mimeType.toLowerCase()] ?? 'bin';
}

export class DriveService {
  constructor(
    private readonly store: DriveStore,
    private readonly provider: StorageProvider,
    private readonly options: {
      environment: AppConfig['environment'];
      /** Reads a stored file to fill in its title and searchable text (optional). */
      enrich?: (
        bytes: Uint8Array,
        mimeType: string,
        originalName: string | null,
      ) => Promise<Partial<DriveMeta> | null>;
      quotaBytes?: number;
      downloadTtlSeconds?: number;
      library?: { whatsAppFolderId(scope: DriveScope): Promise<string> };
    },
  ) {}

  private async folderFor(
    scope: DriveScope,
    destination: DriveDestination | undefined,
  ): Promise<string | null> {
    if (destination !== 'whatsapp') return destination?.folderId ?? null;
    // A file must never be lost because its folder could not be made.
    return (
      (await this.options.library?.whatsAppFolderId(scope).catch(() => null)) ??
      null
    );
  }

  private get quota(): number {
    return this.options.quotaBytes ?? DRIVE_QUOTA_BYTES;
  }

  async usage(accountId: string): Promise<DriveUsage> {
    const [used, files] = await Promise.all([
      this.store.usedBytes(accountId),
      this.store.count(accountId),
    ]);
    return this.toUsage(used, files);
  }

  private toUsage(used: number, files: number): DriveUsage {
    const quota = this.quota;
    return {
      usedBytes: used,
      quotaBytes: quota,
      freeBytes: Math.max(0, quota - used),
      files,
      percent: Math.min(100, Math.round((used / quota) * 100)),
      nearLimit: used >= quota * DRIVE_WARN_RATIO,
    };
  }

  /** Stores a file for the account, refusing anything that would pass the quota. */
  async save(scope: DriveScope, input: SaveInput): Promise<SaveResult> {
    const size = input.bytes.byteLength;
    if (size <= 0) return { ok: false, reason: 'too_large' };
    if (isBlocked(input.mimeType, input.originalName))
      return { ok: false, reason: 'blocked_type' };

    const id = randomUUID();
    const storageKey = buildStoragePath({
      environment: this.options.environment,
      businessId: scope.businessId,
      purpose: 'documents',
      assetId: id,
      mimeType: input.mimeType,
      ownerType: 'drive',
      extension: extensionFor(input.mimeType, input.originalName),
    });
    const meta: DriveMeta = {
      title: clip(input.meta.title, 120) || 'Untitled file',
      category: clip(input.meta.category, 30).toLowerCase() || 'other',
      summary: clip(input.meta.summary, 500),
      keywords: clip(input.meta.keywords, 300),
      extractedText: clip(input.meta.extractedText, DRIVE_MAX_TEXT_CHARS),
      docDate: input.meta.docDate ?? null,
    };
    const folderId = await this.folderFor(scope, input.destination);

    const reserved = await this.store.reserve({
      ...scope,
      id,
      storageKey,
      mimeType: input.mimeType,
      fileSize: size,
      originalName: input.originalName?.slice(0, 200) ?? null,
      meta,
      quotaBytes: this.quota,
      folderId,
    });
    if (!reserved.ok) {
      return {
        ok: false,
        reason: 'quota',
        usage: this.toUsage(
          reserved.usedBytes,
          await this.store.count(scope.accountId),
        ),
      };
    }

    try {
      await this.provider.putObject({
        key: storageKey,
        body: input.bytes,
        mimeType: input.mimeType,
      });
      const checksum = createHash('sha256').update(input.bytes).digest('hex');
      await this.store.markReady(id, this.provider.bucket, checksum);
    } catch {
      await this.provider.delete(storageKey).catch(() => {});
      await this.store.release(id).catch(() => {});
      return { ok: false, reason: 'storage' };
    }
    await this.store.settleFolder(scope, id);

    const file = await this.store.get(scope, id);
    const usage = await this.usage(scope.accountId);
    return {
      ok: true,
      file:
        file ??
        ({
          id,
          ...scope,
          storageKey,
          title: meta.title,
          category: meta.category,
          summary: meta.summary,
          mimeType: input.mimeType,
          fileSize: size,
          docDate: meta.docDate,
          createdAt: new Date(),
          folderId,
          starred: false,
          updatedAt: new Date(),
          trashedAt: null,
          trashRootId: null,
        } as DriveFile),
      usage,
      warning: usage.nearLimit
        ? `Your Drive is ${usage.percent}% full. Delete files you no longer need and empty Trash to make space.`
        : null,
    };
  }

  /**
   * Stores a file of any size from a stream (the web upload link). Space is
   * reserved for the declared size first, and the stream may not exceed it, so
   * the quota stays exact.
   */
  async saveStream(
    scope: DriveScope,
    input: {
      body: AsyncIterable<Uint8Array>;
      declaredSize: number;
      mimeType: string;
      originalName: string;
      destination?: DriveDestination;
      /** Chosen by the sender, so sending the same file again is harmless. */
      id?: string;
    },
  ): Promise<SaveResult> {
    if (!(input.declaredSize > 0)) return { ok: false, reason: 'too_large' };
    if (isBlocked(input.mimeType, input.originalName))
      return { ok: false, reason: 'blocked_type' };
    if (!this.provider.putStream) return { ok: false, reason: 'storage' };

    const earlier = input.id ? await this.store.get(scope, input.id) : null;
    if (earlier) {
      // Already stored: read the body so the connection closes cleanly.
      for await (const _ of input.body);
      const usage = await this.usage(scope.accountId);
      return { ok: true, file: earlier, usage, warning: null };
    }

    const id = input.id ?? randomUUID();
    const storageKey = buildStoragePath({
      environment: this.options.environment,
      businessId: scope.businessId,
      purpose: 'documents',
      assetId: id,
      mimeType: input.mimeType,
      ownerType: 'drive',
      extension: extensionFor(input.mimeType, input.originalName),
    });
    const baseTitle = clip(
      input.originalName.replace(/\.[a-z0-9]{1,6}$/i, ''),
      120,
    );
    const meta: DriveMeta = {
      title: baseTitle || 'Uploaded file',
      category: 'other',
      summary: '',
      keywords: clip(input.originalName, 200),
      extractedText: '',
      docDate: null,
    };
    const folderId = await this.folderFor(scope, input.destination);
    const reserved = await this.store.reserve({
      ...scope,
      id,
      storageKey,
      mimeType: input.mimeType,
      fileSize: input.declaredSize,
      originalName: input.originalName.slice(0, 200),
      meta,
      quotaBytes: this.quota,
      folderId,
    });
    if (!reserved.ok) {
      return {
        ok: false,
        reason: 'quota',
        usage: this.toUsage(
          reserved.usedBytes,
          await this.store.count(scope.accountId),
        ),
      };
    }

    const hash = createHash('sha256');
    let received = 0;
    const declared = input.declaredSize;
    async function* counted() {
      for await (const chunk of input.body) {
        received += chunk.byteLength;
        if (received > declared) throw new Error('file larger than declared');
        hash.update(chunk);
        yield chunk;
      }
    }
    try {
      await this.provider.putStream({
        key: storageKey,
        body: counted(),
        mimeType: input.mimeType,
      });
      if (received !== declared) throw new Error('incomplete upload');
      await this.store.markReady(id, this.provider.bucket, hash.digest('hex'));
    } catch {
      await this.provider.delete(storageKey).catch(() => {});
      await this.store.release(id).catch(() => {});
      return { ok: false, reason: 'storage' };
    }
    await this.store.settleFolder(scope, id);

    // Small enough to read: fill in title, summary and searchable text.
    if (this.options.enrich && declared <= 12 * 1024 * 1024) {
      const whatsapp = input.destination === 'whatsapp';
      const read = () =>
        this.describe(id, storageKey, input, meta, { rename: whatsapp });
      // The WhatsApp reply names the file, so it waits; the app does not.
      if (whatsapp) await read();
      else this.readLater(read);
    }

    const file = await this.store.get(scope, id);
    const usage = await this.usage(scope.accountId);
    return {
      ok: true,
      file: file as DriveFile,
      usage,
      warning: usage.nearLimit
        ? `Your Drive is ${usage.percent}% full. Delete files you no longer need and empty Trash to make space.`
        : null,
    };
  }

  private reading = 0;
  private readonly toRead: (() => Promise<void>)[] = [];
  private whenRead: (() => void)[] = [];

  private readLater(task: () => Promise<void>): void {
    this.toRead.push(task);
    this.readNext();
  }

  private readNext(): void {
    while (this.reading < READS_AT_ONCE) {
      const task = this.toRead.shift();
      if (!task) break;
      this.reading++;
      void task().finally(() => {
        this.reading--;
        this.readNext();
      });
    }
    if (this.reading === 0) {
      for (const done of this.whenRead) done();
      this.whenRead = [];
    }
  }

  /** Resolves once every file waiting to be read has been. */
  settled(): Promise<void> {
    if (this.reading === 0) return Promise.resolve();
    return new Promise((done) => this.whenRead.push(done));
  }

  /** Never throws: the file is stored and keeps its file-name title. */
  private async describe(
    id: string,
    storageKey: string,
    input: { mimeType: string; originalName: string },
    meta: DriveMeta,
    { rename }: { rename: boolean },
  ): Promise<void> {
    try {
      const object = await this.provider.getObject(storageKey);
      const found = await this.options.enrich?.(
        object.body,
        input.mimeType,
        input.originalName,
      );
      if (!found?.title) return;
      // A file uploaded in the app keeps its own name, as in Google Drive,
      // including one given to it while it was being read.
      const { title: _, ...rest } = { ...meta, ...found };
      await this.store.updateMeta(
        id,
        rename ? { ...rest, title: clip(found.title, 120) } : rest,
      );
    } catch {
      /* only the description is missing */
    }
  }

  /** A second copy of a file; `folderId` undefined keeps it beside the original. */
  async copy(
    scope: DriveScope,
    id: string,
    folderId?: string | null,
  ): Promise<SaveResult | { ok: false; reason: 'not_found' }> {
    const source = await this.store.get(scope, id);
    const details = source ? await this.store.details(scope, id) : null;
    if (!source || !details) return { ok: false, reason: 'not_found' };

    const copyId = randomUUID();
    const storageKey = buildStoragePath({
      environment: this.options.environment,
      businessId: scope.businessId,
      purpose: 'documents',
      assetId: copyId,
      mimeType: source.mimeType,
      ownerType: 'drive',
      extension: extensionFor(source.mimeType, source.storageKey),
    });
    const reserved = await this.store.reserve({
      ...scope,
      id: copyId,
      storageKey,
      mimeType: source.mimeType,
      fileSize: source.fileSize,
      originalName: null,
      meta: { ...details.meta, title: clip(`Copy of ${source.title}`, 120) },
      quotaBytes: this.quota,
      folderId: folderId === undefined ? source.folderId : folderId,
    });
    if (!reserved.ok) {
      return {
        ok: false,
        reason: 'quota',
        usage: this.toUsage(
          reserved.usedBytes,
          await this.store.count(scope.accountId),
        ),
      };
    }
    try {
      await this.provider.copy({
        sourceKey: source.storageKey,
        destinationKey: storageKey,
      });
      await this.store.markReady(
        copyId,
        this.provider.bucket,
        details.checksum,
      );
    } catch {
      await this.provider.delete(storageKey).catch(() => {});
      await this.store.release(copyId).catch(() => {});
      return { ok: false, reason: 'storage' };
    }
    await this.store.settleFolder(scope, copyId);
    const file = (await this.store.get(scope, copyId)) as DriveFile;
    const usage = await this.usage(scope.accountId);
    return { ok: true, file, usage, warning: null };
  }

  search(scope: DriveScope, filter: DriveSearchFilter): Promise<DriveFile[]> {
    return this.store.search(scope, filter);
  }

  get(scope: DriveScope, id: string): Promise<DriveFile | null> {
    return this.store.get(scope, id);
  }

  /** Short-lived signed link; only for a file that belongs to this business. */
  async downloadLink(
    scope: DriveScope,
    id: string,
  ): Promise<{ file: DriveFile; url: string; expiresAt: Date } | null> {
    const file = await this.store.get(scope, id);
    if (!file) return null;
    const link = await this.provider.createDownloadUrl({
      key: file.storageKey,
      expiresInSeconds: this.options.downloadTtlSeconds ?? 600,
    });
    return { file, url: link.url, expiresAt: link.expiresAt };
  }

  /** Frees the space immediately, then removes the stored object. */
  async remove(scope: DriveScope, id: string): Promise<DriveFile | null> {
    const file = await this.store.remove(scope, id);
    if (file) await this.provider.delete(file.storageKey).catch(() => {});
    return file;
  }
}
