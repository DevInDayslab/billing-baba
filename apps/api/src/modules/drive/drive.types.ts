export const DRIVE_QUOTA_BYTES = 2 * 1024 * 1024 * 1024; // 2 GB per account, hard limit
export const DRIVE_WARN_RATIO = 0.9;
export const DRIVE_MAX_TEXT_CHARS = 8000;

export const DRIVE_TRASH_DAYS = 30;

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
  /** Null = My Drive. */
  folderId: string | null;
  starred: boolean;
  updatedAt: Date;
  trashedAt: Date | null;
  /** Id of the item whose deletion put this one in Trash. */
  trashRootId: string | null;
};

export type DriveFolder = {
  id: string;
  accountId: string;
  businessId: string;
  parentId: string | null;
  name: string;
  color: string | null;
  starred: boolean;
  /** `whatsapp` marks the folder WhatsApp files arrive in. */
  systemKey: string | null;
  createdAt: Date;
  updatedAt: Date;
  trashedAt: Date | null;
  trashRootId: string | null;
};

export type DriveFolderPatch = Partial<
  Pick<
    DriveFolder,
    | 'name'
    | 'color'
    | 'parentId'
    | 'starred'
    | 'systemKey'
    | 'trashedAt'
    | 'trashRootId'
  >
>;

export type DriveFilePatch = Partial<
  Pick<
    DriveFile,
    'title' | 'folderId' | 'starred' | 'trashedAt' | 'trashRootId'
  >
>;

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
  folderId: string | null;
};

export type ReserveResult = { ok: true } | { ok: false; usedBytes: number };

/** Persistence for Drive (interface so tests can fake it). */
export interface DriveStore {
  /** Atomically checks the account's quota and reserves space (race-safe). */
  reserve(input: ReserveInput): Promise<ReserveResult>;
  /** Replaces the searchable details of a stored file (after the file was read). */
  updateMeta(id: string, meta: Partial<DriveMeta>): Promise<void>;
  /** Records the stored object and makes the file visible. */
  markReady(id: string, bucket: string, checksum: string): Promise<void>;
  /** Gives the space back (upload failed). */
  release(id: string): Promise<void>;
  usedBytes(accountId: string): Promise<number>;
  count(accountId: string): Promise<number>;
  search(scope: DriveScope, filter: DriveSearchFilter): Promise<DriveFile[]>;
  get(scope: DriveScope, id: string): Promise<DriveFile | null>;
  /** Searchable details and checksum of a live file (used to copy it). */
  details(
    scope: DriveScope,
    id: string,
  ): Promise<{ meta: DriveMeta; checksum: string } | null>;
  /** Moves a file to My Drive if its folder is missing or in Trash. */
  settleFolder(scope: DriveScope, id: string): Promise<void>;
  /** Soft-deletes (space is freed at once) and returns the file, or null if not found. */
  remove(scope: DriveScope, id: string): Promise<DriveFile | null>;
}

/** Folders and Trash (interface so tests can fake it). */
export interface DriveLibraryStore {
  /** Runs `work` alone for this account, in one transaction. */
  withLock<T>(
    accountId: string,
    work: (tx: DriveLibraryStore) => Promise<T>,
  ): Promise<T>;
  /** Trashed folders included. */
  listFolders(scope: DriveScope): Promise<DriveFolder[]>;
  /** Ready, not permanently deleted; trashed included. */
  listFiles(scope: DriveScope): Promise<DriveFile[]>;
  insertFolder(
    scope: DriveScope,
    folder: {
      id: string;
      parentId: string | null;
      name: string;
      systemKey: string | null;
    },
  ): Promise<DriveFolder>;
  patchFolders(
    scope: DriveScope,
    ids: string[],
    patch: DriveFolderPatch,
  ): Promise<void>;
  patchFiles(
    scope: DriveScope,
    ids: string[],
    patch: DriveFilePatch,
  ): Promise<void>;
  deleteFolders(scope: DriveScope, ids: string[]): Promise<void>;
  /** Removes for good and returns what was removed. */
  deleteFiles(scope: DriveScope, ids: string[]): Promise<DriveFile[]>;
  /** Scopes holding something trashed before `before`. */
  listExpiredTrash(before: Date): Promise<DriveScope[]>;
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
