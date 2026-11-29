export const DRIVE_QUOTA_BYTES = 2 * 1024 * 1024 * 1024; // 2 GB per account, hard limit
export const DRIVE_WARN_RATIO = 0.9;
export const DRIVE_MAX_TEXT_CHARS = 8000;

export type DriveMeta = {
  title: string;
  category: string;
  summary: string;
  keywords: string;
  extractedText: string;
  docDate: string | null;
};

export type DriveFile = {
  id: string;
  accountId: string;
  businessId: string;
  storageKey: string;
  title: string;
  category: string;
  summary: string;
  mimeType: string;
  fileSize: number;
  docDate: string | null;
  createdAt: Date;
};

export type DriveScope = { accountId: string; businessId: string };

export type DriveSearchFilter = {
  /** Keywords (title, category, summary, keywords and extracted text are searched). */
  terms: string[];
  from?: string;
  to?: string;
  category?: string;
  limit: number;
  offset?: number;
};

export type ReserveInput = DriveScope & {
  id: string;
  storageKey: string;
  mimeType: string;
  fileSize: number;
  originalName: string | null;
  meta: DriveMeta;
  quotaBytes: number;
};

export type ReserveResult = { ok: true } | { ok: false; usedBytes: number };

/** Persistence for Drive (interface so tests can fake it). */
export interface DriveStore {
  /** Atomically checks the account's quota and reserves space (race-safe). */
  reserve(input: ReserveInput): Promise<ReserveResult>;
  /** Replaces the searchable details of a stored file (after the file was read). */
  updateMeta(id: string, meta: DriveMeta): Promise<void>;
  /** Records the stored object and makes the file visible. */
  markReady(id: string, bucket: string, checksum: string): Promise<void>;
  /** Gives the space back (upload failed). */
  release(id: string): Promise<void>;
  usedBytes(accountId: string): Promise<number>;
  count(accountId: string): Promise<number>;
  search(scope: DriveScope, filter: DriveSearchFilter): Promise<DriveFile[]>;
  get(scope: DriveScope, id: string): Promise<DriveFile | null>;
  /** Soft-deletes (space is freed at once) and returns the file, or null if not found. */
  remove(scope: DriveScope, id: string): Promise<DriveFile | null>;
}

export type DriveUsage = {
  usedBytes: number;
  quotaBytes: number;
  freeBytes: number;
  files: number;
  percent: number;
  nearLimit: boolean;
};

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  if (bytes < 1024 ** 3) return `${(bytes / 1024 ** 2).toFixed(1)} MB`;
  return `${(bytes / 1024 ** 3).toFixed(2)} GB`;
}
