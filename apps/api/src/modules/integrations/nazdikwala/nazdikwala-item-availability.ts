import { and, eq, gt, inArray, sql } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { items, stockLevels } from '../../../db/schema/inventory/tables';

export type ItemAvailabilityRow = {
  billing_baba_item_id: string;
  available_to_sell_quantity: string;
  base_unit: string;
  computed_at: string;
};

export async function computeItemAvailableToSell(
  businessId: string,
  itemId: string,
): Promise<ItemAvailabilityRow | null> {
  const db = getDb();
  if (!db) {
    return null;
  }

  const [item] = await db
    .select({
      baseUnit: items.baseUnit,
      hasStockTracking: items.hasStockTracking,
    })
    .from(items)
    .where(and(eq(items.id, itemId), eq(items.businessId, businessId)))
    .limit(1);
  if (!item) {
    return null;
  }

  if (!item.hasStockTracking) {
    return {
      billing_baba_item_id: itemId,
      available_to_sell_quantity: '0.0000',
      base_unit: item.baseUnit,
      computed_at: new Date().toISOString(),
    };
  }

  const [stock] = await db
    .select({
      total: sql<string>`COALESCE(SUM(${stockLevels.quantity}::numeric), 0)`,
    })
    .from(stockLevels)
    .where(
      and(
        eq(stockLevels.businessId, businessId),
        eq(stockLevels.itemId, itemId),
        eq(stockLevels.isDeleted, false),
      ),
    );

  const available = Number(stock?.total ?? 0);
  return {
    billing_baba_item_id: itemId,
    available_to_sell_quantity: available.toFixed(4),
    base_unit: item.baseUnit,
    computed_at: new Date().toISOString(),
  };
}

export async function listItemAvailabilityForBusiness(
  businessId: string,
  input: {
    itemIds?: string[];
    limit: number;
    cursor?: string | null;
  },
): Promise<{ data: ItemAvailabilityRow[]; next_cursor: string | null }> {
  const db = getDb();
  if (!db) {
    return { data: [], next_cursor: null };
  }

  const limit = Math.min(Math.max(input.limit || 50, 1), 200);

  const filters = [
    eq(items.businessId, businessId),
    eq(items.isDeleted, false),
    eq(items.hasStockTracking, true),
  ];
  if (input.itemIds && input.itemIds.length > 0) {
    filters.push(inArray(items.id, input.itemIds.slice(0, 200)));
  }
  if (input.cursor) {
    filters.push(gt(items.id, input.cursor));
  }

  const rows = await db
    .select({ id: items.id })
    .from(items)
    .where(and(...filters))
    .orderBy(items.id)
    .limit(limit + 1);

  const pageIds = rows.slice(0, limit).map((r) => r.id);
  const data: ItemAvailabilityRow[] = [];
  for (const id of pageIds) {
    const row = await computeItemAvailableToSell(businessId, id);
    if (row) {
      data.push(row);
    }
  }

  const next_cursor =
    rows.length > limit ? (pageIds[pageIds.length - 1] ?? null) : null;

  return { data, next_cursor };
}
