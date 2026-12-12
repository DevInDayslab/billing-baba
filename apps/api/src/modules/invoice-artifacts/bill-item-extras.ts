import { and, desc, eq, inArray } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { itemImages, items } from '../../db/schema/inventory/tables';

export type BillItemExtras = {
  hsn: string | null;
  /** The item's barcode, the nearest thing to a product code. */
  code: string | null;
  mrp: string | null;
  /** Data URL of the item's main photo, when asked for and readable. */
  imageSrc: string | null;
};

/**
 * Item fields only the "BillingBaba bills" layouts print. Photos are read from the business's own
 * stored media (never from a free-form URL) and only when `readImage` is given.
 */
export async function loadBillItemExtras(
  db: Database,
  businessId: string,
  itemIds: string[],
  readImage?: (mediaAssetId: string) => Promise<string | null>,
): Promise<Map<string, BillItemExtras>> {
  const ids = [...new Set(itemIds)];
  if (ids.length === 0) return new Map();

  const rows = await db
    .select({
      id: items.id,
      hsn: items.hsnCode,
      code: items.barcode,
      mrp: items.mrp,
      marketPrice: items.marketPrice,
    })
    .from(items)
    .where(and(eq(items.businessId, businessId), inArray(items.id, ids)));

  const assetByItem = new Map<string, string>();
  if (readImage) {
    const images = await db
      .select({
        itemId: itemImages.itemId,
        mediaAssetId: itemImages.mediaAssetId,
      })
      .from(itemImages)
      .where(
        and(
          eq(itemImages.businessId, businessId),
          eq(itemImages.isDeleted, false),
          inArray(itemImages.itemId, ids),
        ),
      )
      .orderBy(desc(itemImages.isPrimary), itemImages.sortOrder);
    for (const image of images) {
      if (image.mediaAssetId && !assetByItem.has(image.itemId))
        assetByItem.set(image.itemId, image.mediaAssetId);
    }
  }

  return new Map(
    await Promise.all(
      rows.map(async (row) => {
        const assetId = assetByItem.get(row.id);
        const extras: BillItemExtras = {
          hsn: row.hsn,
          code: row.code,
          mrp: row.mrp ?? row.marketPrice,
          imageSrc: assetId && readImage ? await readImage(assetId) : null,
        };
        return [row.id, extras] as const;
      }),
    ),
  );
}
