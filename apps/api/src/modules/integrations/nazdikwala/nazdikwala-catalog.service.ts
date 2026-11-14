import { and, asc, eq, gt, or, sql } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { items } from '../../../db/schema/inventory/tables';

export type CatalogListQuery = {
  businessId: string;
  limit: number;
  cursor?: string | null;
  updatedSince?: string | null;
};

export type CatalogItemDto = {
  id: string;
  barcode: string | null;
  sku: string | null;
  name: string;
  updated_at: string;
  status: string;
  base_unit: string;
  sale_price: string;
  has_stock_tracking: boolean;
  is_deleted: boolean;
  media?: Array<{ id: string; url?: string }>;
};

export async function listNazdikwalaCatalogItems(
  query: CatalogListQuery,
): Promise<{ data: CatalogItemDto[]; next_cursor: string | null }> {
  const db = getDb();
  if (!db) {
    return { data: [], next_cursor: null };
  }

  const limit = Math.min(Math.max(query.limit || 50, 1), 200);
  const filters = [
    eq(items.businessId, query.businessId),
    eq(items.isDeleted, false),
  ];

  if (query.updatedSince) {
    const since = new Date(query.updatedSince);
    if (!Number.isNaN(since.getTime())) {
      filters.push(gt(items.updatedAt, since));
    }
  }

  if (query.cursor) {
    const [cursorRow] = await db
      .select({ updatedAt: items.updatedAt, id: items.id })
      .from(items)
      .where(and(eq(items.id, query.cursor), eq(items.businessId, query.businessId)))
      .limit(1);
    if (cursorRow) {
      filters.push(
        or(
          gt(items.updatedAt, cursorRow.updatedAt),
          and(
            eq(items.updatedAt, cursorRow.updatedAt),
            gt(items.id, cursorRow.id),
          ),
        )!,
      );
    }
  }

  const rows = await db
    .select({
      id: items.id,
      barcode: items.barcode,
      shortName: items.shortName,
      name: items.name,
      updatedAt: items.updatedAt,
      baseUnit: items.baseUnit,
      salePrice: items.salePrice,
      hasStockTracking: items.hasStockTracking,
      primaryImageUrl: items.primaryImageUrl,
    })
    .from(items)
    .where(and(...filters))
    .orderBy(asc(items.updatedAt), asc(items.id))
    .limit(limit + 1);

  const page = rows.slice(0, limit);
  const data: CatalogItemDto[] = page.map((row) => ({
    id: row.id,
    barcode: row.barcode,
    sku: row.shortName ?? row.id,
    name: row.name,
    updated_at: row.updatedAt.toISOString(),
    status: 'active',
    base_unit: row.baseUnit,
    sale_price: String(row.salePrice ?? '0'),
    has_stock_tracking: row.hasStockTracking,
    is_deleted: false,
    ...(row.primaryImageUrl
      ? { media: [{ id: row.id, url: row.primaryImageUrl }] }
      : {}),
  }));

  const next_cursor =
    rows.length > limit ? (page[page.length - 1]?.id ?? null) : null;

  return { data, next_cursor };
}