import { and, desc, eq, gte, isNull, lte, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { mediaAssets } from '../../db/schema/storage/tables';
import { driveFiles } from '../../db/schema/whatsapp/tables';
import type {
  DriveFile,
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
  };
}

const escapeLike = (s: string) => s.replace(/[\\%_]/g, (m) => `\\${m}`);

export class DbDriveStore implements DriveStore {
  constructor(private readonly db: Database) {}

  async reserve(input: ReserveInput): Promise<ReserveResult> {
    return this.db.transaction(async (tx) => {
      // One writer per account at a time: the check and the insert cannot interleave.
      await tx.execute(
        sql`select pg_advisory_xact_lock(hashtextextended(${`drive:${input.accountId}`}, 0))`,
      );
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

  async updateMeta(id: string, meta: DriveMeta): Promise<void> {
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
      .where(and(liveSpace(accountId), eq(driveFiles.status, 'ready')));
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
        ),
      )
      .limit(1);
    return row ? toFile(row) : null;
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
}
