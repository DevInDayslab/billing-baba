import type { Database } from '../../../db/client';
import { AppError } from '../../../shared/errors/app-error';
import { getDefaultGodown } from '../../inventory/inventory-stock.service';
import { recordMovementAndUpdateStock } from '../../inventory/inventory-stock.service';
import { normalizeMoney, parseMoney } from '../../inventory/inventory.utils';
import { ItemRepository } from '../../inventory/item.repository';
import type { RowMutationInput } from './sync-apply.types';

type OpeningPayload = {
  openingQuantity?: string;
  openingCostPerUnit?: string;
  openingGodownId?: string;
  location?: {
    godown_id: string;
    rack?: string;
    shelf?: string;
  };
};

function readOpeningPayload(
  payload: Record<string, unknown>,
): OpeningPayload | null {
  const openingQuantity = payload.opening_quantity;
  if (openingQuantity === undefined || openingQuantity === null) {
    return null;
  }
  return {
    openingQuantity: String(openingQuantity),
    openingCostPerUnit:
      payload.opening_cost_per_unit != null
        ? String(payload.opening_cost_per_unit)
        : undefined,
    openingGodownId:
      payload.opening_godown_id != null
        ? String(payload.opening_godown_id)
        : undefined,
    location:
      payload.location != null &&
      typeof payload.location === 'object' &&
      payload.location !== null
        ? (payload.location as OpeningPayload['location'])
        : undefined,
  };
}

function readLocationPayload(
  payload: Record<string, unknown>,
): OpeningPayload['location'] | null {
  const raw = payload.location;
  if (raw == null || typeof raw !== 'object') {
    return null;
  }
  const location = raw as Record<string, unknown>;
  const godownId = location.godown_id;
  if (typeof godownId !== 'string' || godownId.trim() === '') {
    return null;
  }
  return {
    godown_id: godownId,
    rack: location.rack != null ? String(location.rack) : undefined,
    shelf: location.shelf != null ? String(location.shelf) : undefined,
  };
}

/**
 * Row sync stores item master fields only; opening stock is applied via inventory
 * movements (same rules as REST item create/update).
 */
export async function applyItemLocationFromSyncRow(
  db: Database,
  input: RowMutationInput,
): Promise<void> {
  if (input.entityType !== 'items' || input.operation === 'delete') {
    return;
  }

  const location = readLocationPayload(input.payload);
  if (!location) {
    return;
  }

  const itemRepository = new ItemRepository(db);
  const godownExists = await itemRepository.godownExists(
    input.businessId,
    location.godown_id,
  );
  if (!godownExists) {
    throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400, {
      location: ['Godown not found'],
    });
  }

  await db.transaction(async (tx) => {
    await itemRepository.upsertLocation(
      tx,
      input.businessId,
      input.entityId,
      {
        godownId: location.godown_id,
        rack: location.rack ?? null,
        shelf: location.shelf ?? null,
      },
      null,
    );
  });
}

export async function applyItemOpeningStockFromSyncRow(
  db: Database,
  input: RowMutationInput,
): Promise<void> {
  if (input.entityType !== 'items' || input.operation === 'delete') {
    return;
  }

  const opening = readOpeningPayload(input.payload);
  if (!opening?.openingQuantity) {
    return;
  }

  const openingQty = parseMoney(opening.openingQuantity ?? '0');
  if (openingQty <= 0) {
    return;
  }

  const itemRepository = new ItemRepository(db);
  const itemRow = await itemRepository.findRowById(
    input.businessId,
    input.entityId,
  );
  if (!itemRow?.hasStockTracking) {
    return;
  }

  const openingCost = normalizeMoney(opening.openingCostPerUnit ?? '0');

  if (openingQty <= 0) {
    return;
  }

  let openingGodownId = opening.openingGodownId;
  if (openingGodownId) {
    const exists = await itemRepository.godownExists(
      input.businessId,
      openingGodownId,
    );
    if (!exists) {
      throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400, {
        opening_godown_id: ['Godown not found'],
      });
    }
  } else {
    const defaultGodown = await getDefaultGodown(db, input.businessId);
    openingGodownId = defaultGodown.id;
  }

  const currentStock = await itemRepository.getTotalStockQuantity(
    input.businessId,
    input.entityId,
  );
  const delta = openingQty - currentStock;
  if (delta === 0) {
    return;
  }

  const hasOtherMovements = await itemRepository.hasNonOpeningMovements(
    input.businessId,
    input.entityId,
  );
  if (hasOtherMovements) {
    throw new AppError('VALIDATION_ERROR', 'Invalid request body', 400, {
      opening_quantity: [
        'Opening stock cannot be changed after other inventory transactions exist. Use Adjust Stock instead.',
      ],
    });
  }

  const movementType =
    currentStock === 0 && delta > 0 ? 'opening' : 'adjustment';

  await db.transaction(async (tx) => {
    await recordMovementAndUpdateStock(db, tx, {
      businessId: input.businessId,
      itemId: input.entityId,
      godownId: openingGodownId!,
      movementType,
      quantityDelta: normalizeMoney(delta),
      costPerUnit: delta > 0 ? openingCost : null,
      unit: itemRow.baseUnit,
      referenceType: 'items',
      referenceId: input.entityId,
      createdBy: null,
    });
  });
}
