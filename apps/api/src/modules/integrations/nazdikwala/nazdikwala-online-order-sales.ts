import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { items } from '../../../db/schema/inventory/tables';
import { AppError } from '../../../shared/errors/app-error';
import {
  ensureWalkInParty,
  walkInPartyIdForBusiness,
} from '../../../shared/parties/walk-in-party';
import { normalizeMoney } from '../../inventory/inventory.utils';
import { SalesDocumentService } from '../../sales/sales-document.service';
import { NAZDIKWALA_MARKETPLACE_DOCUMENT_SERIES } from '../../sales/sales-finalize.service';

export async function finalizeOnlineOrderAsSalesDocument(input: {
  businessId: string;
  accountId: string;
  userId?: string;
  externalOrderId: string;
  orderPayload: Record<string, unknown>;
}): Promise<{ salesDocumentId: string; documentNumber: string | null }> {
  const db = getDb();
  if (!db) {
    throw new AppError(
      'DATABASE_NOT_CONFIGURED',
      'Database is not configured',
      503,
    );
  }

  const partyId = walkInPartyIdForBusiness(input.businessId);
  await ensureWalkInParty(db, input.businessId, partyId);

  const lines = (input.orderPayload.lines ?? []) as Array<
    Record<string, unknown>
  >;
  if (lines.length === 0) {
    throw new AppError('VALIDATION_ERROR', 'Order has no lines', 422);
  }

  const sales = new SalesDocumentService();
  const orderNumber = String(
    input.orderPayload.order_number ?? input.externalOrderId,
  );

  const doc = await sales.createDocument(
    input.businessId,
    input.accountId,
    input.userId,
    {
      document_type: 'bill_of_supply',
      document_series: NAZDIKWALA_MARKETPLACE_DOCUMENT_SERIES,
      party_id: partyId,
      is_gst_formal: false,
      notes: `Nazdikwala marketplace order ${orderNumber}`,
    },
  );

  let sortOrder = 0;
  for (const line of lines) {
    const itemId = String(line.billing_baba_item_id ?? '');
    const [item] = await db
      .select({ baseUnit: items.baseUnit })
      .from(items)
      .where(and(eq(items.id, itemId), eq(items.businessId, input.businessId)))
      .limit(1);
    if (!item) {
      throw new AppError('NOT_FOUND', 'Mapped item not found', 404);
    }

    const qtyRaw = line.quantity;
    const quantity =
      typeof qtyRaw === 'number'
        ? normalizeMoney(String(qtyRaw))
        : normalizeMoney(String(qtyRaw ?? '1'));
    const unitPriceMinor = Number(line.unit_price_minor ?? 0);
    const unitPrice = normalizeMoney((unitPriceMinor / 100).toFixed(4));
    const unitName = String(line.unit_name ?? item.baseUnit).trim();
    const unit = unitName.length > 0 ? unitName : item.baseUnit;

    await sales.addLine(
      input.businessId,
      input.accountId,
      input.userId,
      doc.id,
      {
        item_id: itemId,
        quantity,
        unit,
        unit_price: unitPrice,
        discount_amount: '0',
        tax_type: 'none',
        tax_rate: '0',
        sort_order: sortOrder++,
      },
    );
  }

  const finalized = await sales.finalizeDocument(
    input.businessId,
    input.accountId,
    input.userId,
    doc.id,
    {},
  );

  return {
    salesDocumentId: doc.id,
    documentNumber: finalized.document_number,
  };
}
