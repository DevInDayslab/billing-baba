import { and, eq } from 'drizzle-orm';
import { randomUUID } from 'node:crypto';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { godowns, items, itemUnits } from '../../../db/schema/inventory/tables';
import { recordMovementAndUpdateStock } from '../../inventory/inventory-stock.service';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import { emitNazdikwalaAvailability } from './nazdikwala-event-emitter';

type OrderWebhookBody = {
  schema_version?: number;
  event_id?: string;
  event_type?: string;
  integration_id?: string;
  data?: Record<string, unknown>;
};

export class NazdikwalaWebhookService {
  private readonly repo = new NazdikwalaIntegrationRepository(getDb()!);

  constructor(private readonly config: AppConfig) {}

  async handleOrderWebhook(
    integrationId: string,
    businessId: string,
    body: OrderWebhookBody,
  ) {
    const eventId = String(body.event_id ?? '');
    if (!eventId) {
      throw new AppError('VALIDATION_ERROR', 'event_id required', 400);
    }
    const isNew = await this.repo.tryInsertInboundEvent({
      integrationId,
      eventId,
      eventType: String(body.event_type ?? 'sync.order.marketplace_created'),
    });
    const data = (body.data ?? {}) as Record<string, unknown>;
    const externalOrderId = String(
      data.external_order_id ?? data.nazdikwala_order_id ?? '',
    );
    if (!externalOrderId) {
      throw new AppError('VALIDATION_ERROR', 'external_order_id required', 400);
    }

    const existing = await this.repo.findOnlineOrder(businessId, externalOrderId);
    if (!isNew && existing) {
      return {
        accepted: true,
        online_order_id: existing.id,
        duplicate: true,
      };
    }

    const orderPayload = (data.order_payload ?? {}) as Record<string, unknown>;
    const totals = (orderPayload.totals ?? {}) as Record<string, unknown>;
    const totalMinor = Number(totals.total_minor ?? 0);
    const totalAmount = (totalMinor / 100).toFixed(2);

    const bbStatus = String(data.bb_online_order_status ?? 'pending');
    const status = normalizeBbOrderStatus(bbStatus);

    const row = await this.repo.upsertOnlineOrder({
      businessId,
      externalOrderId,
      status,
      totalAmount,
      orderPayload,
    });

    return {
      accepted: true,
      online_order_id: row.id,
    };
  }

  async handleMovementWebhook(
    integrationId: string,
    businessId: string,
    body: Record<string, unknown>,
  ) {
    const eventId = String(body.event_id ?? '');
    if (!eventId) {
      throw new AppError('VALIDATION_ERROR', 'event_id required', 400);
    }
    const isNew = await this.repo.tryInsertInboundEvent({
      integrationId,
      eventId,
      eventType: String(body.event_type ?? 'sync.inventory.movement_intent_requested'),
    });
    if (!isNew) {
      return { accepted: true, duplicate: true };
    }

    const data = (body.data ?? {}) as Record<string, unknown>;
    const movementIntentId = String(data.movement_intent_id ?? '');
    const itemId = String(data.billing_baba_item_id ?? '');
    const unitName = String(data.unit_name ?? '');
    const quantity = String(data.quantity ?? '0');

    if (!itemId || !unitName) {
      throw new AppError('VALIDATION_ERROR', 'Invalid movement payload', 400);
    }

    const db = getDb()!;
    const [item] = await db
      .select()
      .from(items)
      .where(and(eq(items.id, itemId), eq(items.businessId, businessId)))
      .limit(1);
    if (!item) {
      throw new AppError('NOT_FOUND', 'Item not found', 404);
    }

    const baseQty = await resolveQuantityInBaseUnit(
      db,
      businessId,
      itemId,
      item.baseUnit,
      unitName,
      quantity,
    );
    if (baseQty === null) {
      throw new AppError('UNIT_NOT_MAPPED', 'Unit not mapped for item', 422, null, false);
    }

    const [godown] = await db
      .select({ id: godowns.id })
      .from(godowns)
      .where(
        and(eq(godowns.businessId, businessId), eq(godowns.isDeleted, false)),
      )
      .limit(1);
    if (!godown) {
      throw new AppError('GODOWN_NOT_FOUND', 'No godown configured', 422);
    }

    await db.transaction(async (tx) => {
      await recordMovementAndUpdateStock(db, tx, {
        businessId,
        itemId,
        godownId: godown.id,
        movementType: 'sale',
        quantityDelta: `-${Math.abs(baseQty).toFixed(4)}`,
        unit: item.baseUnit,
        referenceId: movementIntentId || null,
        referenceType: 'nazdikwala_order',
        notes: 'Nazdikwala marketplace movement intent',
      });
    });

    void emitNazdikwalaAvailability(this.config, {
      integrationId,
      businessId,
      itemId,
    });

    return { accepted: true };
  }
}

function normalizeBbOrderStatus(
  status: string,
): 'pending' | 'accepted' | 'rejected' | 'completed' {
  if (status === 'accepted') return 'accepted';
  if (status === 'rejected') return 'rejected';
  if (status === 'completed') return 'completed';
  return 'pending';
}

async function resolveQuantityInBaseUnit(
  db: NonNullable<ReturnType<typeof getDb>>,
  businessId: string,
  itemId: string,
  baseUnit: string,
  unitName: string,
  quantity: string,
): Promise<number | null> {
  const qty = Number(quantity);
  if (!Number.isFinite(qty)) {
    return null;
  }
  const normalizedUnit = unitName.trim().toLowerCase();
  const normalizedBase = baseUnit.trim().toLowerCase();
  if (normalizedUnit === normalizedBase) {
    return qty;
  }
  const [unitRow] = await db
    .select()
    .from(itemUnits)
    .where(
      and(
        eq(itemUnits.businessId, businessId),
        eq(itemUnits.itemId, itemId),
        eq(itemUnits.unitName, unitName),
        eq(itemUnits.isDeleted, false),
      ),
    )
    .limit(1);
  if (!unitRow) {
    return null;
  }
  const factor = Number(unitRow.conversionFactor);
  if (!Number.isFinite(factor) || factor <= 0) {
    return null;
  }
  return qty * factor;
}