/**
 * Copies products that vendors add to their own items into the global master
 * library. Runs in the background so saving an item never waits on Gemini.
 * Progress is stored in `library_item_sync`, so retries survive restarts.
 */
import { and, asc, eq, inArray, isNull, lte, or, sql } from 'drizzle-orm';
import { type Database, getDb } from '../../db/client';
import { businesses } from '../../db/schema/business/tables';
import {
  libraryItemSync,
  libraryItems,
} from '../../db/schema/inventory/library.table';
import { brands, categories, items } from '../../db/schema/inventory/tables';
import {
  type EnrichRequest,
  geminiLibraryEnricher,
  type LibraryEnricher,
} from './library-enrichment.gemini';
import {
  buildDraft,
  type Enrichment,
  type LibraryDraft,
  missingDetails,
  type TaxonomyPair,
} from './library-sync.merge';

const BATCH_SIZE = 20;
const MAX_ATTEMPTS = 5;
const RETRY_DELAYS_MS = [60_000, 300_000, 1_800_000, 7_200_000];
const LEASE_MS = 5 * 60_000;
const DEBOUNCE_MS = 5_000;

type Job = EnrichRequest & { itemId: string; attempts: number };
type Executor = Pick<Database, 'select'>;
type SyncStatus = 'added' | 'duplicate' | 'skipped';

export type BatchResult = {
  /** Items picked up in this batch. */
  claimed: number;
  /** Gemini was unreachable, so further batches should wait. */
  geminiFailed: boolean;
};

const errorMessage = (error: unknown) =>
  (error instanceof Error ? error.message : String(error)).slice(0, 500);

/** Only live products are copied: no services, no deleted items. */
const isSyncableProduct = and(
  eq(items.itemType, 'product'),
  eq(items.isDeleted, false),
);

export class LibrarySyncService {
  constructor(
    private readonly db: Database,
    private readonly enricher: LibraryEnricher = geminiLibraryEnricher,
  ) {}

  async processBatch(): Promise<BatchResult> {
    const claimed = await this.claim();
    if (claimed.size === 0) return { claimed: 0, geminiFailed: false };

    const result = { claimed: claimed.size, geminiFailed: false };
    const jobs = await this.loadJobs(claimed);

    // Known products (for example, imports from the library) cost no API call.
    const unknown: Job[] = [];
    for (const job of jobs) {
      const draft = buildDraft(job, {}, []);
      const existingId = await this.findDuplicate(this.db, draft);
      if (existingId) {
        await this.finish(this.db, job.itemId, 'duplicate', existingId);
      } else {
        unknown.push(job);
      }
    }
    if (unknown.length === 0) return result;

    const taxonomy: TaxonomyPair[] = await this.db
      .selectDistinct({
        industry: libraryItems.industry,
        category: libraryItems.category,
      })
      .from(libraryItems)
      .where(eq(libraryItems.isActive, true));

    let answers: Map<string, Enrichment>;
    try {
      answers = await this.enricher.enrich(unknown.map(toRequest), taxonomy);
    } catch (error) {
      for (const job of unknown) await this.retry(job, errorMessage(error));
      return { ...result, geminiFailed: true };
    }

    const products: Array<{ job: Job; ai: Enrichment }> = [];
    for (const job of unknown) {
      const ai = answers.get(job.ref);
      if (!ai || typeof ai.isProduct !== 'boolean') {
        await this.retry(job, 'Gemini returned no answer for this item');
      } else if (!ai.isProduct) {
        console.log(`[LibrarySync] skipped (not a product): ${job.name}`);
        await this.finish(this.db, job.itemId, 'skipped', null);
      } else {
        products.push({ job, ai });
      }
    }

    // Ask again for whatever is still missing.
    const gaps = products.flatMap(({ job, ai }) => {
      const missing = missingDetails(buildDraft(job, ai, taxonomy));
      return missing.length > 0 ? [{ ...toRequest(job), missing }] : [];
    });
    let details = new Map<string, Enrichment>();
    let detailError: string | null = null;
    if (gaps.length > 0) {
      try {
        details = await this.enricher.fillMissing(gaps);
      } catch (error) {
        detailError = errorMessage(error);
        result.geminiFailed = true;
      }
    }

    for (const { job, ai } of products) {
      const gap = gaps.find((entry) => entry.ref === job.ref);
      // On the last attempt the item is added with whatever is known.
      if (gap && detailError && job.attempts < MAX_ATTEMPTS) {
        await this.retry(job, detailError);
        continue;
      }

      const merged: Enrichment = { ...ai };
      for (const field of gap?.missing ?? []) {
        merged[field] = details.get(job.ref)?.[field];
      }

      try {
        const draft = buildDraft(job, merged, taxonomy);
        await this.save(job.itemId, draft);
        // Later items in this batch reuse a newly created category.
        taxonomy.push({
          industry: draft.industry,
          category: draft.category,
        });
      } catch (error) {
        await this.retry(job, errorMessage(error));
      }
    }

    return result;
  }

  /** When the next retry is due, or null when nothing is waiting. */
  async nextRetryAt(): Promise<Date | null> {
    const [row] = await this.db
      .select({ at: libraryItemSync.nextAttemptAt })
      .from(libraryItemSync)
      .innerJoin(items, eq(items.id, libraryItemSync.itemId))
      .where(and(eq(libraryItemSync.status, 'pending'), isSyncableProduct))
      .orderBy(asc(libraryItemSync.nextAttemptAt))
      .limit(1);
    return row?.at ?? null;
  }

  /** Leases up to one batch; returns attempt numbers keyed by item id. */
  private async claim(): Promise<Map<string, number>> {
    const now = new Date();
    const due = await this.db
      .select({ id: items.id })
      .from(items)
      .leftJoin(libraryItemSync, eq(libraryItemSync.itemId, items.id))
      .where(
        and(
          isSyncableProduct,
          or(
            isNull(libraryItemSync.itemId),
            and(
              eq(libraryItemSync.status, 'pending'),
              lte(libraryItemSync.nextAttemptAt, now),
            ),
          ),
        ),
      )
      .orderBy(asc(items.createdAt))
      .limit(BATCH_SIZE);
    if (due.length === 0) return new Map();

    const lease = new Date(now.getTime() + LEASE_MS);
    const rows = await this.db
      .insert(libraryItemSync)
      .values(
        due.map(({ id }) => ({
          itemId: id,
          attempts: 1,
          nextAttemptAt: lease,
        })),
      )
      .onConflictDoUpdate({
        target: libraryItemSync.itemId,
        set: {
          attempts: sql`${libraryItemSync.attempts} + 1`,
          nextAttemptAt: lease,
          updatedAt: now,
        },
        // Another instance may have claimed the row since it was selected.
        setWhere: and(
          eq(libraryItemSync.status, 'pending'),
          lte(libraryItemSync.nextAttemptAt, now),
        ),
      })
      .returning({
        itemId: libraryItemSync.itemId,
        attempts: libraryItemSync.attempts,
      });

    return new Map(rows.map((row) => [row.itemId, row.attempts]));
  }

  private async loadJobs(claimed: Map<string, number>): Promise<Job[]> {
    const rows = await this.db
      .select({
        itemId: items.id,
        name: items.name,
        category: categories.name,
        brand: brands.name,
        hsnCode: items.hsnCode,
        mrp: items.mrp,
        taxRate: items.defaultTaxRate,
        baseUnit: items.baseUnit,
        barcode: items.barcode,
        businessCategory: businesses.businessCategory,
      })
      .from(items)
      .innerJoin(businesses, eq(businesses.id, items.businessId))
      .leftJoin(
        categories,
        and(
          eq(categories.id, items.categoryId),
          eq(categories.isDeleted, false),
        ),
      )
      .leftJoin(
        brands,
        and(eq(brands.id, items.brandId), eq(brands.isDeleted, false)),
      )
      .where(inArray(items.id, [...claimed.keys()]))
      .orderBy(asc(items.createdAt));

    return rows.map((row, index) => ({
      ...row,
      ref: String(index + 1),
      attempts: claimed.get(row.itemId)!,
    }));
  }

  private async findDuplicate(
    db: Executor,
    draft: Pick<LibraryDraft, 'name' | 'barcode'>,
  ): Promise<string | null> {
    // Inactive rows count too, so a removed entry is not added again.
    const [row] = await db
      .select({ id: libraryItems.id })
      .from(libraryItems)
      .where(
        or(
          sql`library_name_key(${libraryItems.name}) = library_name_key(${draft.name})`,
          draft.barcode ? eq(libraryItems.barcode, draft.barcode) : undefined,
        ),
      )
      .limit(1);
    return row?.id ?? null;
  }

  private async save(itemId: string, draft: LibraryDraft): Promise<void> {
    await this.db.transaction(async (tx) => {
      // Serialises two vendors adding the same product at the same moment.
      await tx.execute(
        sql`SELECT pg_advisory_xact_lock(hashtext(library_name_key(${draft.name})))`,
      );

      const existingId = await this.findDuplicate(tx, draft);
      if (existingId) {
        await this.finish(tx, itemId, 'duplicate', existingId);
        return;
      }

      // Match the spelling of a brand the library already has.
      let brand = draft.brand;
      if (brand) {
        const [known] = await tx
          .select({ brand: libraryItems.brand })
          .from(libraryItems)
          .where(sql`lower(${libraryItems.brand}) = lower(${brand})`)
          .limit(1);
        brand = known?.brand ?? brand;
      }

      const [created] = await tx
        .insert(libraryItems)
        .values({ ...draft, brand, source: 'vendor' })
        .returning({ id: libraryItems.id });
      await this.finish(tx, itemId, 'added', created!.id);
      console.log(
        `[LibrarySync] added "${draft.name}" to ${draft.industry} / ${draft.category}`,
      );
    });
  }

  private async finish(
    db: Pick<Database, 'update'>,
    itemId: string,
    status: SyncStatus,
    libraryItemId: string | null,
  ): Promise<void> {
    await db
      .update(libraryItemSync)
      .set({ status, libraryItemId, lastError: null, updatedAt: new Date() })
      .where(eq(libraryItemSync.itemId, itemId));
  }

  private async retry(job: Job, reason: string): Promise<void> {
    const exhausted = job.attempts >= MAX_ATTEMPTS;
    const delay = RETRY_DELAYS_MS[job.attempts - 1] ?? 0;
    console.warn(
      `[LibrarySync] attempt ${job.attempts} failed for "${job.name}": ${reason}`,
    );
    await this.db
      .update(libraryItemSync)
      .set({
        status: exhausted ? 'failed' : 'pending',
        nextAttemptAt: new Date(Date.now() + delay),
        lastError: reason,
        updatedAt: new Date(),
      })
      .where(eq(libraryItemSync.itemId, job.itemId));
  }
}

function toRequest({ itemId, attempts, ...request }: Job): EnrichRequest {
  return request;
}

let debounceTimer: ReturnType<typeof setTimeout> | null = null;
let retryTimer: ReturnType<typeof setTimeout> | null = null;
let running = false;
let rerunRequested = false;

function isLibrarySyncEnabled(): boolean {
  return (
    process.env.NODE_ENV !== 'test' &&
    process.env.LIBRARY_AUTO_SYNC?.trim().toLowerCase() !== 'false' &&
    Boolean(process.env.GEMINI_API_KEY?.trim())
  );
}

/**
 * Asks the worker to look for new products. Safe to call after any item save:
 * calls close together share one run, and it never throws.
 */
export function scheduleLibrarySync(): void {
  if (debounceTimer || !isLibrarySyncEnabled()) return;
  debounceTimer = setTimeout(() => {
    debounceTimer = null;
    void drain();
  }, DEBOUNCE_MS);
  debounceTimer.unref();
}

async function drain(): Promise<void> {
  if (running) {
    rerunRequested = true;
    return;
  }
  running = true;
  try {
    const db = getDb();
    if (!db) return;
    const service = new LibrarySyncService(db);

    let batch: BatchResult;
    do {
      batch = await service.processBatch();
    } while (batch.claimed > 0 && !batch.geminiFailed);

    // Timer only while something is waiting; no idle polling of the database.
    if (retryTimer) clearTimeout(retryTimer);
    retryTimer = null;
    const next = await service.nextRetryAt();
    if (next) {
      const delay = Math.max(next.getTime() - Date.now(), RETRY_DELAYS_MS[0]!);
      retryTimer = setTimeout(() => void drain(), delay);
      retryTimer.unref();
    }
  } catch (error) {
    console.error(`[LibrarySync] run failed: ${errorMessage(error)}`);
  } finally {
    running = false;
    if (rerunRequested) {
      rerunRequested = false;
      scheduleLibrarySync();
    }
  }
}
