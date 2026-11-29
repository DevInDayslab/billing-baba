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

export type SaveInput = {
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
    },
  ) {}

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
    if (BLOCKED_MIME.test(input.mimeType))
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

    const reserved = await this.store.reserve({
      ...scope,
      id,
      storageKey,
      mimeType: input.mimeType,
      fileSize: size,
      originalName: input.originalName?.slice(0, 200) ?? null,
      meta,
      quotaBytes: this.quota,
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
        } as DriveFile),
      usage,
      warning: usage.nearLimit
        ? `Your Drive is ${usage.percent}% full. Delete files you no longer need to make space.`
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
    },
  ): Promise<SaveResult> {
    if (!(input.declaredSize > 0)) return { ok: false, reason: 'too_large' };
    if (BLOCKED_MIME.test(input.mimeType))
      return { ok: false, reason: 'blocked_type' };
    if (!this.provider.putStream) return { ok: false, reason: 'storage' };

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
    const reserved = await this.store.reserve({
      ...scope,
      id,
      storageKey,
      mimeType: input.mimeType,
      fileSize: input.declaredSize,
      originalName: input.originalName.slice(0, 200),
      meta,
      quotaBytes: this.quota,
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

    // Small enough to read: fill in title, summary and searchable text.
    if (this.options.enrich && declared <= 12 * 1024 * 1024) {
      try {
        const object = await this.provider.getObject(storageKey);
        const found = await this.options.enrich(
          object.body,
          input.mimeType,
          input.originalName,
        );
        if (found?.title)
          await this.store.updateMeta(id, {
            ...meta,
            ...found,
            title: clip(found.title, 120),
          });
      } catch {
        /* the file is stored; it just keeps its file-name title */
      }
    }

    const file = await this.store.get(scope, id);
    const usage = await this.usage(scope.accountId);
    return {
      ok: true,
      file: file as DriveFile,
      usage,
      warning: usage.nearLimit
        ? `Your Drive is ${usage.percent}% full. Delete files you no longer need to make space.`
        : null,
    };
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
