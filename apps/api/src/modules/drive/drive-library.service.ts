import { randomUUID } from 'node:crypto';
import type { StorageProvider } from '../../providers/storage';
import { AppError } from '../../shared/errors/app-error';
import {
  DRIVE_TRASH_DAYS,
  type DriveFile,
  type DriveFolder,
  type DriveLibraryStore,
  type DriveScope,
} from './drive.types';

export type DriveItems = { fileIds: string[]; folderIds: string[] };

const DAY_MS = 86_400_000;
export const WHATSAPP_FOLDER_KEY = 'whatsapp';
export const WHATSAPP_FOLDER_NAME = 'WhatsApp';

type Tree = { folders: DriveFolder[]; files: DriveFile[] };

const notFound = (what: 'File' | 'Folder') =>
  new AppError('NOT_FOUND', `${what} not found`, 404);

function cleanName(name: string): string {
  const trimmed = name.trim();
  if (!trimmed || trimmed.length > 120)
    throw new AppError(
      'DRIVE_INVALID_NAME',
      'Names must be 1 to 120 characters long.',
      400,
    );
  return trimmed;
}

/** `id` and everything inside it (safe against a corrupt parent loop). */
function subtree(folders: DriveFolder[], id: string): Set<string> {
  const inside = new Set([id]);
  let grew = true;
  while (grew) {
    grew = false;
    for (const f of folders) {
      if (f.parentId && inside.has(f.parentId) && !inside.has(f.id)) {
        inside.add(f.id);
        grew = true;
      }
    }
  }
  return inside;
}

/** Folders, moving things around and Trash. File bytes are handled by DriveService. */
export class DriveLibraryService {
  constructor(
    private readonly store: DriveLibraryStore,
    private readonly provider: StorageProvider,
    private readonly now: () => Date = () => new Date(),
  ) {}

  async tree(scope: DriveScope): Promise<Tree> {
    const [folders, files] = await Promise.all([
      this.store.listFolders(scope),
      this.store.listFiles(scope),
    ]);
    return { folders, files };
  }

  /** One writer per account, with the current tree in hand. */
  private change<T>(
    scope: DriveScope,
    work: (tx: DriveLibraryStore, tree: Tree) => Promise<T>,
  ): Promise<T> {
    return this.store.withLock(scope.accountId, async (tx) =>
      work(tx, {
        folders: await tx.listFolders(scope),
        files: await tx.listFiles(scope),
      }),
    );
  }

  private liveFolder(tree: Tree, id: string): DriveFolder {
    const folder = tree.folders.find((f) => f.id === id && !f.trashedAt);
    if (!folder) throw notFound('Folder');
    return folder;
  }

  async createFolder(
    scope: DriveScope,
    input: { id?: string; name: string; parentId: string | null },
  ): Promise<DriveFolder> {
    const name = cleanName(input.name);
    return this.change(scope, async (tx, tree) => {
      const existing = tree.folders.find((f) => f.id === input.id);
      if (existing) return existing;
      if (input.parentId) this.liveFolder(tree, input.parentId);
      return tx.insertFolder(scope, {
        id: input.id ?? randomUUID(),
        parentId: input.parentId,
        name,
        systemKey: null,
      });
    });
  }

  async updateFolder(
    scope: DriveScope,
    id: string,
    patch: {
      name?: string;
      color?: string | null;
      parentId?: string | null;
      starred?: boolean;
    },
  ): Promise<DriveFolder> {
    const name = patch.name === undefined ? undefined : cleanName(patch.name);
    return this.change(scope, async (tx, tree) => {
      this.liveFolder(tree, id);
      if (patch.parentId) {
        this.liveFolder(tree, patch.parentId);
        if (subtree(tree.folders, id).has(patch.parentId))
          throw new AppError(
            'DRIVE_INVALID_MOVE',
            'A folder cannot be moved into itself.',
            400,
          );
      }
      await tx.patchFolders(scope, [id], {
        ...patch,
        ...(name === undefined ? {} : { name }),
      });
      const folders = await tx.listFolders(scope);
      return folders.find((f) => f.id === id) as DriveFolder;
    });
  }

  async updateFile(
    scope: DriveScope,
    id: string,
    patch: { title?: string; folderId?: string | null; starred?: boolean },
  ): Promise<DriveFile> {
    const title =
      patch.title === undefined ? undefined : cleanName(patch.title);
    return this.change(scope, async (tx, tree) => {
      const file = tree.files.find((f) => f.id === id && !f.trashedAt);
      if (!file) throw notFound('File');
      if (patch.folderId) this.liveFolder(tree, patch.folderId);
      const changes = {
        ...patch,
        ...(title === undefined ? {} : { title }),
      };
      await tx.patchFiles(scope, [id], changes);
      return { ...file, ...changes, updatedAt: this.now() };
    });
  }

  trash(scope: DriveScope, items: DriveItems): Promise<void> {
    return this.change(scope, async (tx, tree) => {
      const at = this.now();
      const goneFolders = new Set<string>();
      const goneFiles = new Set<string>();
      const mark = async (
        root: string,
        folderIds: string[],
        fileIds: string[],
      ) => {
        const patch = { trashedAt: at, trashRootId: root };
        await tx.patchFolders(scope, folderIds, patch);
        await tx.patchFiles(scope, fileIds, patch);
        for (const id of folderIds) goneFolders.add(id);
        for (const id of fileIds) goneFiles.add(id);
      };
      // Folders first: a selected item inside a selected folder goes with it.
      for (const id of items.folderIds) {
        if (goneFolders.has(id)) continue;
        this.liveFolder(tree, id);
        const inside = subtree(tree.folders, id);
        await mark(
          id,
          tree.folders
            .filter((f) => inside.has(f.id) && !f.trashedAt)
            .map((f) => f.id),
          tree.files
            .filter((f) => f.folderId && inside.has(f.folderId) && !f.trashedAt)
            .map((f) => f.id),
        );
      }
      for (const id of items.fileIds) {
        if (goneFiles.has(id)) continue;
        if (!tree.files.some((f) => f.id === id && !f.trashedAt))
          throw notFound('File');
        await mark(id, [], [id]);
      }
    });
  }

  /** One file to Trash (the WhatsApp delete); null if it is not there. */
  async trashFile(scope: DriveScope, id: string): Promise<DriveFile | null> {
    const file = (await this.store.listFiles(scope)).find(
      (f) => f.id === id && !f.trashedAt,
    );
    if (!file) return null;
    await this.trash(scope, { fileIds: [id], folderIds: [] });
    return file;
  }

  /** Ids of items that are Trash entries of their own. */
  private roots(tree: Tree, items: DriveItems): string[] {
    const isRoot = (x: { id: string; trashRootId: string | null }) =>
      x.trashRootId === x.id;
    return [
      ...tree.folders.filter(
        (f) => isRoot(f) && items.folderIds.includes(f.id),
      ),
      ...tree.files.filter((f) => isRoot(f) && items.fileIds.includes(f.id)),
    ].map((x) => x.id);
  }

  restore(scope: DriveScope, items: DriveItems): Promise<void> {
    return this.change(scope, async (tx, tree) => {
      const roots = new Set(this.roots(tree, items));
      if (!roots.size) throw notFound('File');
      const back = (x: { trashRootId: string | null }) =>
        x.trashRootId !== null && roots.has(x.trashRootId);
      const folders = tree.folders.filter(back);
      const files = tree.files.filter(back);
      const clear = { trashedAt: null, trashRootId: null };
      // Only one live folder may be the WhatsApp folder.
      const taken = tree.folders.some(
        (f) => f.systemKey === WHATSAPP_FOLDER_KEY && !f.trashedAt,
      );
      const duplicates = folders
        .filter((f) => f.systemKey === WHATSAPP_FOLDER_KEY)
        .slice(taken ? 0 : 1)
        .map((f) => f.id);
      await tx.patchFolders(scope, duplicates, { systemKey: null });
      await tx.patchFolders(
        scope,
        folders.map((f) => f.id),
        clear,
      );
      await tx.patchFiles(
        scope,
        files.map((f) => f.id),
        clear,
      );
      const alive = new Set(
        tree.folders.filter((f) => !f.trashedAt || back(f)).map((f) => f.id),
      );
      await tx.patchFolders(
        scope,
        folders
          .filter(
            (f) => roots.has(f.id) && f.parentId && !alive.has(f.parentId),
          )
          .map((f) => f.id),
        { parentId: null },
      );
      await tx.patchFiles(
        scope,
        files
          .filter(
            (f) => roots.has(f.id) && f.folderId && !alive.has(f.folderId),
          )
          .map((f) => f.id),
        { folderId: null },
      );
    });
  }

  /** Removes Trash entries for good. Returns the bytes freed. */
  async deleteForever(scope: DriveScope, items: DriveItems): Promise<number> {
    const removed = await this.change(scope, async (tx, tree) =>
      this.destroy(tx, scope, tree, new Set(this.roots(tree, items))),
    );
    return this.deleteObjects(removed);
  }

  async emptyTrash(scope: DriveScope): Promise<number> {
    const removed = await this.change(scope, async (tx, tree) => {
      const roots = [...tree.folders, ...tree.files]
        .map((x) => x.trashRootId)
        .filter((id): id is string => id !== null);
      return this.destroy(tx, scope, tree, new Set(roots));
    });
    return this.deleteObjects(removed);
  }

  /** Deletes what has sat in Trash for DRIVE_TRASH_DAYS. Returns files removed. */
  async purgeExpired(): Promise<number> {
    const before = new Date(this.now().getTime() - DRIVE_TRASH_DAYS * DAY_MS);
    let count = 0;
    for (const scope of await this.store.listExpiredTrash(before)) {
      const removed = await this.change(scope, async (tx, tree) => {
        const roots = [...tree.folders, ...tree.files]
          .filter((x) => x.trashedAt && x.trashedAt < before)
          .map((x) => x.trashRootId)
          .filter((id): id is string => id !== null);
        return this.destroy(tx, scope, tree, new Set(roots));
      });
      await this.deleteObjects(removed);
      count += removed.length;
    }
    return count;
  }

  private async destroy(
    tx: DriveLibraryStore,
    scope: DriveScope,
    tree: Tree,
    roots: Set<string>,
  ): Promise<DriveFile[]> {
    const doomed = (x: { trashRootId: string | null }) =>
      x.trashRootId !== null && roots.has(x.trashRootId);
    const removed = await tx.deleteFiles(
      scope,
      tree.files.filter(doomed).map((f) => f.id),
    );
    await tx.deleteFolders(
      scope,
      tree.folders.filter(doomed).map((f) => f.id),
    );
    return removed;
  }

  /** After the database change, so a failed delete never loses a listed file. */
  private async deleteObjects(files: DriveFile[]): Promise<number> {
    for (const f of files)
      await this.provider.delete(f.storageKey).catch(() => {});
    return files.reduce((n, f) => n + f.fileSize, 0);
  }

  /** The folder WhatsApp files land in; made again if it was trashed. */
  whatsAppFolderId(scope: DriveScope): Promise<string> {
    return this.change(scope, async (tx, tree) => {
      const found = tree.folders.find(
        (f) => f.systemKey === WHATSAPP_FOLDER_KEY && !f.trashedAt,
      );
      if (found) return found.id;
      const made = await tx.insertFolder(scope, {
        id: randomUUID(),
        parentId: null,
        name: WHATSAPP_FOLDER_NAME,
        systemKey: WHATSAPP_FOLDER_KEY,
      });
      return made.id;
    });
  }
}
