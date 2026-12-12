import {
  and,
  desc,
  eq,
  gte,
  inArray,
  isNotNull,
  isNull,
  lt,
  lte,
  sql,
} from 'drizzle-orm';
import type { Database } from '../../db/client';
import { mediaAssets } from '../../db/schema/storage/tables';
import { driveFiles, driveFolders } from '../../db/schema/whatsapp/tables';
import type {
  DriveFile,
  DriveFilePatch,
  DriveFolder,
  DriveFolderPatch,
  DriveLibraryStore,
  DriveMeta,
  DriveScope,
  DriveSearchFilter,
  DriveStore,
  ReserveInput,
  ReserveResult,
} from './drive.types';

/** A reservation whose upload never finished stops counting after this long. */
const STALE_RESERVATION_MINUTES = 60;

const liveSpace = (accountId: string) =>
  and(
    eq(driveFiles.accountId, accountId),
    isNull(driveFiles.deletedAt),
    sql`(${driveFiles.status} = 'ready' or ${driveFiles.createdAt} > now() - interval '${sql.raw(String(STALE_RESERVATION_MINUTES))} minutes')`,
  );

function toFile(row: typeof driveFiles.$inferSelect): DriveFile {
  return {
    id: row.id,
    accountId: row.accountId,
    businessId: row.businessId,
    storageKey: row.storageKey,
    title: row.title,
    category: row.category,
    summary: row.summary,
    mimeType: row.mimeType,
    fileSize: row.fileSize,
    docDate: row.docDate,
    createdAt: row.createdAt,
    folderId: row.folderId,
    starred: row.starred,
    updatedAt: row.updatedAt,
    trashedAt: row.trashedAt,
    trashRootId: row.trashRootId,
  };
}

function toFolder(row: typeof driveFolders.$inferSelect): DriveFolder {
  return {
    id: row.id,
    accountId: row.accountId,
    businessId: row.businessId,
    parentId: row.parentId,
    name: row.name,
    color: row.color,
    starred: row.starred,
    systemKey: row.systemKey,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    trashedAt: row.trashedAt,
    trashRootId: row.trashRootId,
  };
}

const lockAccount = (accountId: string) =>
  sql`select pg_advisory_xact_lock(hashtextextended(${`drive:${accountId}`}, 0))`;

const filesIn = (scope: DriveScope) =>
  and(
    eq(driveFiles.accountId, scope.accountId),
    eq(driveFiles.businessId, scope.businessId),
    isNull(driveFiles.deletedAt),
  );

const foldersIn = (scope: DriveScope) =>
  and(
    eq(driveFolders.accountId, scope.accountId),
    eq(driveFolders.businessId, scope.businessId),
  );

const escapeLike = (s: string) => s.replace(/[\\%_]/g, (m) => `\\${m}`);

export class DbDriveStore implements DriveStore, DriveLibraryStore {
  constructor(private readonly db: Database) {}

  async reserve(input: ReserveInput): Promise<ReserveResult> {
    return this.db.transaction(async (tx) => {
      // One writer per account at a time: the check and the insert cannot interleave.
      await tx.execute(lockAccount(input.accountId));
      const [row] = await tx
        .select({
          used: sql<string>`coalesce(sum(${driveFiles.fileSize}), 0)`,
        })
        .from(driveFiles)
        .where(liveSpace(input.accountId));
      const used = Number(row?.used ?? 0);
      if (used + input.fileSize > input.quotaBytes) {
        return { ok: false, usedBytes: used } as const;
      }
      await tx.insert(driveFiles).values({
        id: input.id,
        accountId: input.accountId,
        businessId: input.businessId,
        storageKey: input.storageKey,
        title: input.meta.title,
        category: input.meta.category,
        summary: input.meta.summary,
        keywords: input.meta.keywords,
        extractedText: input.meta.extractedText,
        originalName: input.originalName,
        mimeType: input.mimeType,
        fileSize: input.fileSize,
        docDate: input.meta.docDate,
        folderId: input.folderId,
        status: 'uploading',
      });
      return { ok: true } as const;
    });
  }

  async markReady(id: string, bucket: string, checksum: string): Promise<void> {
    await this.db.transaction(async (tx) => {
      const [file] = await tx
        .select()
        .from(driveFiles)
        .where(eq(driveFiles.id, id))
        .limit(1);
      if (!file) throw new Error('drive file missing');
      const [asset] = await tx
        .insert(mediaAssets)
        .values({
          businessId: file.businessId,
          storageKey: file.storageKey,
          bucket,
          purpose: 'documents',
          visibility: 'private',
          mimeType: file.mimeType,
          fileSize: file.fileSize,
          checksum,
          ownerType: 'drive',
          ownerId: file.id,
          status: 'ready',
          uploadedBy: file.accountId,
          processingStatus: 'skipped',
        })
        .returning({ id: mediaAssets.id });
      await tx
        .update(driveFiles)
        .set({ status: 'ready', assetId: asset?.id ?? null })
        .where(eq(driveFiles.id, id));
    });
  }

  async updateMeta(id: string, meta: Partial<DriveMeta>): Promise<void> {
    await this.db
      .update(driveFiles)
      .set({
        title: meta.title,
        category: meta.category,
        summary: meta.summary,
        keywords: meta.keywords,
        extractedText: meta.extractedText,
        docDate: meta.docDate,
      })
      .where(eq(driveFiles.id, id));
  }

  async release(id: string): Promise<void> {
    await this.db.delete(driveFiles).where(eq(driveFiles.id, id));
  }

  async usedBytes(accountId: string): Promise<number> {
    const [row] = await this.db
      .select({ used: sql<string>`coalesce(sum(${driveFiles.fileSize}), 0)` })
      .from(driveFiles)
      .where(liveSpace(accountId));
    return Number(row?.used ?? 0);
  }

  async count(accountId: string): Promise<number> {
    const [row] = await this.db
      .select({ n: sql<string>`count(*)` })
      .from(driveFiles)
      .where(
        and(
          liveSpace(accountId),
          eq(driveFiles.status, 'ready'),
          isNull(driveFiles.trashedAt),
        ),
      );
    return Number(row?.n ?? 0);
  }

  async search(
    scope: DriveScope,
    filter: DriveSearchFilter,
  ): Promise<DriveFile[]> {
    const conditions = [
      eq(driveFiles.accountId, scope.accountId),
      eq(driveFiles.businessId, scope.businessId),
      eq(driveFiles.status, 'ready'),
      isNull(driveFiles.deletedAt),
      isNull(driveFiles.trashedAt),
    ];
    if (filter.from)
      conditions.push(
        gte(driveFiles.createdAt, new Date(`${filter.from}T00:00:00+05:30`)),
      );
    if (filter.to)
      conditions.push(
        lte(driveFiles.createdAt, new Date(`${filter.to}T23:59:59+05:30`)),
      );
    if (filter.category)
      conditions.push(eq(driveFiles.category, filter.category.toLowerCase()));

    const terms = filter.terms.slice(0, 8);
    // Every term can match anywhere; more (and better-placed) matches rank higher.
    const score = (t: string) => {
      const p = `%${escapeLike(t.toLowerCase())}%`;
      return sql`(case when lower(${driveFiles.title}) like ${p} then 4 else 0 end
        + case when lower(${driveFiles.keywords}) like ${p} then 3 else 0 end
        + case when lower(${driveFiles.category}) like ${p} then 2 else 0 end
        + case when lower(${driveFiles.summary}) like ${p} then 2 else 0 end
        + case when lower(${driveFiles.extractedText}) like ${p} then 1 else 0 end
        + case when lower(coalesce(${driveFiles.originalName}, '')) like ${p} then 2 else 0 end)`;
    };
    const total = terms.length ? sql.join(terms.map(score), sql` + `) : sql`0`;
    if (terms.length) conditions.push(sql`${total} > 0`);

    const rows = await this.db
      .select()
      .from(driveFiles)
      .where(and(...conditions))
      .orderBy(
        ...(terms.length
          ? [sql`${total} desc`, desc(driveFiles.createdAt)]
          : [desc(driveFiles.createdAt)]),
      )
      .limit(filter.limit)
      .offset(filter.offset ?? 0);
    return rows.map(toFile);
  }

  async get(scope: DriveScope, id: string): Promise<DriveFile | null> {
    const [row] = await this.db
      .select()
      .from(driveFiles)
      .where(
        and(
          eq(driveFiles.id, id),
          eq(driveFiles.accountId, scope.accountId),
          eq(driveFiles.businessId, scope.businessId),
          eq(driveFiles.status, 'ready'),
          isNull(driveFiles.deletedAt),
          isNull(driveFiles.trashedAt),
        ),
      )
      .limit(1);
    return row ? toFile(row) : null;
  }

  async details(
    scope: DriveScope,
    id: string,
  ): Promise<{ meta: DriveMeta; checksum: string } | null> {
    const [row] = await this.db
      .select({ file: driveFiles, checksum: mediaAssets.checksum })
      .from(driveFiles)
      .leftJoin(mediaAssets, eq(mediaAssets.id, driveFiles.assetId))
      .where(
        and(
          filesIn(scope),
          eq(driveFiles.id, id),
          eq(driveFiles.status, 'ready'),
          isNull(driveFiles.trashedAt),
        ),
      )
      .limit(1);
    if (!row) return null;
    const f = row.file;
    return {
      meta: {
        title: f.title,
        category: f.category,
        summary: f.summary,
        keywords: f.keywords,
        extractedText: f.extractedText,
        docDate: f.docDate,
      },
      checksum: row.checksum ?? '',
    };
  }

  async settleFolder(scope: DriveScope, id: string): Promise<void> {
    await this.db.transaction(async (tx) => {
      await tx.execute(lockAccount(scope.accountId));
      await tx
        .update(driveFiles)
        .set({ folderId: null })
        .where(
          and(
            filesIn(scope),
            eq(driveFiles.id, id),
            sql`${driveFiles.folderId} is not null and not exists (
              select 1 from drive_folders d
               where d.id = ${driveFiles.folderId}
                 and d.account_id = ${scope.accountId}::uuid
                 and d.business_id = ${scope.businessId}::uuid
                 and d.trashed_at is null)`,
          ),
        );
    });
  }

  async remove(scope: DriveScope, id: string): Promise<DriveFile | null> {
    return this.db.transaction(async (tx) => {
      const [row] = await tx
        .update(driveFiles)
        .set({ deletedAt: new Date() })
        .where(
          and(
            eq(driveFiles.id, id),
            eq(driveFiles.accountId, scope.accountId),
            eq(driveFiles.businessId, scope.businessId),
            isNull(driveFiles.deletedAt),
          ),
        )
        .returning();
      if (!row) return null;
      await tx
        .update(mediaAssets)
        .set({ isDeleted: true, deletedAt: new Date() })
        .where(eq(mediaAssets.id, row.assetId ?? row.id));
      return toFile(row);
    });
  }

  async withLock<T>(
    accountId: string,
    work: (tx: DriveLibraryStore) => Promise<T>,
  ): Promise<T> {
    return this.db.transaction(async (tx) => {
      await tx.execute(lockAccount(accountId));
      return work(new DbDriveStore(tx as unknown as Database));
    });
  }

  async listFolders(scope: DriveScope): Promise<DriveFolder[]> {
    const rows = await this.db
      .select()
      .from(driveFolders)
      .where(foldersIn(scope));
    return rows.map(toFolder);
  }

  async listFiles(scope: DriveScope): Promise<DriveFile[]> {
    const rows = await this.db
      .select()
      .from(driveFiles)
      .where(and(filesIn(scope), eq(driveFiles.status, 'ready')))
      .orderBy(desc(driveFiles.createdAt));
    return rows.map(toFile);
  }

  async insertFolder(
    scope: DriveScope,
    folder: {
      id: string;
      parentId: string | null;
      name: string;
      systemKey: string | null;
    },
  ): Promise<DriveFolder> {
    const [row] = await this.db
      .insert(driveFolders)
      .values({ ...scope, ...folder })
      .returning();
    if (!row) throw new Error('drive folder insert failed');
    return toFolder(row);
  }

  async patchFolders(
    scope: DriveScope,
    ids: string[],
    patch: DriveFolderPatch,
  ): Promise<void> {
    if (!ids.length) return;
    await this.db
      .update(driveFolders)
      .set({ ...patch, updatedAt: new Date() })
      .where(and(foldersIn(scope), inArray(driveFolders.id, ids)));
  }

  async patchFiles(
    scope: DriveScope,
    ids: string[],
    patch: DriveFilePatch,
  ): Promise<void> {
    if (!ids.length) return;
    await this.db
      .update(driveFiles)
      .set({ ...patch, updatedAt: new Date() })
      .where(and(filesIn(scope), inArray(driveFiles.id, ids)));
  }

  async deleteFolders(scope: DriveScope, ids: string[]): Promise<void> {
    if (!ids.length) return;
    await this.db
      .delete(driveFolders)
      .where(and(foldersIn(scope), inArray(driveFolders.id, ids)));
  }

  async deleteFiles(scope: DriveScope, ids: string[]): Promise<DriveFile[]> {
    if (!ids.length) return [];
    const rows = await this.db
      .update(driveFiles)
      .set({ deletedAt: new Date() })
      .where(and(filesIn(scope), inArray(driveFiles.id, ids)))
      .returning();
    const assetIds = rows.map((r) => r.assetId ?? r.id);
    if (assetIds.length) {
      await this.db
        .update(mediaAssets)
        .set({ isDeleted: true, deletedAt: new Date() })
        .where(inArray(mediaAssets.id, assetIds));
    }
    return rows.map(toFile);
  }

  async listExpiredTrash(before: Date): Promise<DriveScope[]> {
    const files = await this.db
      .selectDistinct({
        accountId: driveFiles.accountId,
        businessId: driveFiles.businessId,
      })
      .from(driveFiles)
      .where(
        and(
          isNull(driveFiles.deletedAt),
          isNotNull(driveFiles.trashedAt),
          lt(driveFiles.trashedAt, before),
        ),
      );
    const folders = await this.db
      .selectDistinct({
        accountId: driveFolders.accountId,
        businessId: driveFolders.businessId,
      })
      .from(driveFolders)
      .where(
        and(
          isNotNull(driveFolders.trashedAt),
          lt(driveFolders.trashedAt, before),
        ),
      );
    const seen = new Map<string, DriveScope>();
    for (const s of [...files, ...folders])
      seen.set(`${s.accountId}:${s.businessId}`, s);
    return [...seen.values()];
  }
}
