import { randomUUID } from 'node:crypto';
import { and, asc, eq, gt, gte, lt, or, sql, type SQL } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { purchaseDocuments } from '../../../db/schema/purchases/tables';
import { salesDocuments } from '../../../db/schema/sales/tables';
import { unitDefinitions } from '../../../db/schema/inventory/tables';
import { ensureWalkInParty } from '../../../shared/parties/walk-in-party';
import { AppError } from '../../../shared/errors/app-error';
import type { RowEntityDef, SyncedRowBase } from './row-entities';
import {
  afterExpenseRowMutation,
  afterExpenseRowRevive,
} from '../../bank-accounts/sync-expense-movement';
import { afterLoanTransactionRowMutation } from '../../bank-accounts/sync-loan-movement';
import { afterOtherIncomeRowMutation } from '../../bank-accounts/sync-other-income-movement';
import { scheduleLibrarySync } from '../../inventory/library-sync.service';
import { rowWriteFailure, withDraftNumberFallback } from './row-errors';
import { getRowEntity, listRowEntities } from './row-entities';
import {
  applyItemLocationFromSyncRow,
  applyItemOpeningStockFromSyncRow,
} from './sync-item-opening-stock';
import type { ApplyOutcome, RowMutationInput } from './sync-apply.types';

export type {
  AcceptedRowResult,
  ApplyOutcome,
  ConflictRowResult,
  FailedRowResult,
  RowMutationInput,
} from './sync-apply.types';

export type PullChange = {
  entity_type: string;
  entity_id: string;
  sync_version: number;
  updated_at: string;
  is_deleted: boolean;
  deleted_at: string | null;
  device_id: string | null;
  payload: Record<string, unknown> | null;
};

/**
 * Applies row mutations with optimistic concurrency on sync_version.
 * Soft-deletes only — never hard-deletes.
 */
export class RowApplier {
  constructor(private readonly db: Database) {}

  async apply(input: RowMutationInput): Promise<ApplyOutcome> {
    const definition = getRowEntity(input.entityType);
    if (!definition) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'NOT_IMPLEMENTED',
          message: `Row entity_type '${input.entityType}' is not registered`,
        },
      };
    }

    if (definition.pullOnly) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'PULL_ONLY_ENTITY',
          message: `Row entity_type '${input.entityType}' is a server-derived projection and cannot be pushed; pull to receive updates`,
        },
      };
    }

    const existing = await this.findRow(
      definition,
      input.businessId,
      input.entityId,
    );
    // Deleting a row the server never received is already done. Rejecting it
    // would leave the delete stuck in the device's queue.
    if (input.operation === 'delete' && !existing) {
      return this.accepted(input, 0, new Date());
    }
    const revivingTombstone =
      Boolean(existing?.isDeleted) &&
      (input.operation === 'update' || input.operation === 'create');
    if (input.entityType === 'sales_document_lines') {
      const lineGuard = await this.guardSalesLineParentDraft(input, existing);
      if (lineGuard) {
        return this.withServerRow(lineGuard, definition, existing);
      }
    }
    if (input.entityType === 'purchase_document_lines') {
      const lineGuard = await this.guardPurchaseLineParentDraft(
        input,
        existing,
      );
      if (lineGuard) {
        return this.withServerRow(lineGuard, definition, existing);
      }
    }
    if (definition.beforeApply) {
      const guardOutcome = await definition.beforeApply(input, existing);
      if (guardOutcome) {
        return this.withServerRow(guardOutcome, definition, existing);
      }
    }

    // Unit names and short names are unique per business. A second device can
    // legitimately create the same unit before either device has pulled the
    // other one. Turn that database uniqueness violation into the normal sync
    // conflict protocol instead of leaving a permanently failing queue item.
    if (
      input.entityType === 'unit_definitions' &&
      input.operation === 'create'
    ) {
      const name = input.payload.name;
      const shortName = input.payload.short_name;
      if (typeof name === 'string' || typeof shortName === 'string') {
        const duplicate = await this.db
          .select()
          .from(unitDefinitions)
          .where(
            and(
              eq(unitDefinitions.businessId, input.businessId),
              eq(unitDefinitions.isDeleted, false),
              or(
                ...(typeof name === 'string'
                  ? [sql`lower(${unitDefinitions.name}) = lower(${name})`]
                  : []),
                ...(typeof shortName === 'string'
                  ? [
                      sql`lower(${unitDefinitions.shortName}) = lower(${shortName})`,
                    ]
                  : []),
              ),
            ),
          )
          .limit(1);
        if (duplicate[0]) {
          const outcome = this.conflict(
            input,
            duplicate[0] as SyncedRowBase,
            definition,
          );
          if (outcome.status === 'conflict') {
            outcome.result.duplicate_of = duplicate[0].id;
            outcome.result.message = 'A unit with this name already exists';
          }
          return outcome;
        }
      }
    }

    if (input.entityType === 'sales_documents') {
      const partyId = input.payload.party_id;
      if (typeof partyId === 'string' && partyId.length > 0) {
        await ensureWalkInParty(this.db, input.businessId, partyId);
      }
    }

    let outcome: ApplyOutcome;
    switch (input.operation) {
      case 'create':
        outcome = await this.applyCreate(definition, input, existing);
        break;
      case 'update':
        outcome = await this.applyUpdate(definition, input, existing);
        break;
      case 'delete':
        outcome = await this.applyDelete(definition, input, existing);
        break;
    }

    if (outcome.status === 'accepted') {
      if (input.entityType === 'expenses') {
        if (revivingTombstone) {
          await afterExpenseRowRevive(this.db, input);
        } else {
          await afterExpenseRowMutation(this.db, input, input.operation);
        }
      }
      if (input.entityType === 'other_incomes') {
        if (!revivingTombstone) {
          await afterOtherIncomeRowMutation(this.db, input, input.operation);
        } else {
          await afterOtherIncomeRowMutation(this.db, input, 'update');
        }
      }
      if (input.entityType === 'loan_transactions') {
        if (!revivingTombstone) {
          await afterLoanTransactionRowMutation(
            this.db,
            input,
            input.operation,
          );
        } else {
          await afterLoanTransactionRowMutation(this.db, input, 'update');
        }
      }
      if (input.entityType === 'items') {
        if (input.operation === 'create') scheduleLibrarySync();
        try {
          await applyItemLocationFromSyncRow(this.db, input);
          await applyItemOpeningStockFromSyncRow(this.db, input);
        } catch (error) {
          if (error instanceof AppError) {
            return {
              status: 'error',
              result: {
                mutation_id: input.mutationId,
                code: error.code,
                message: error.message,
              },
            };
          }
          throw error;
        }
      }
    }

    return outcome;
  }

  async pullChanges(input: {
    businessId: string;
    entityTypes?: string[];
    cursorUpdatedAt: Date;
    cursorId: string;
    limit: number;
  }): Promise<{ changes: PullChange[]; hasMore: boolean }> {
    const definitions = listRowEntities().filter((def) => {
      if (!input.entityTypes || input.entityTypes.length === 0) return true;
      return input.entityTypes.includes(def.entityType);
    });

    const perEntityLimit = input.limit + 1;

    const changed = await this.entitiesChangedSince(
      definitions,
      input.businessId,
      input.cursorUpdatedAt,
      input.cursorId,
    );
    if (changed.length === 0) {
      return { changes: [], hasMore: false };
    }

    const rowsByDefinition = await Promise.all(
      changed.map((definition) =>
        this.listSince(
          definition,
          input.businessId,
          input.cursorUpdatedAt,
          input.cursorId,
          perEntityLimit,
        ),
      ),
    );

    const collected: PullChange[] = [];
    for (let i = 0; i < changed.length; i++) {
      const definition = changed[i]!;
      for (const row of rowsByDefinition[i]!) {
        collected.push(this.toPullChange(definition, row));
      }
    }

    // Same order the keyset condition uses: (millisecond timestamp, uuid).
    collected.sort((a, b) => {
      if (a.updated_at !== b.updated_at) {
        return a.updated_at < b.updated_at ? -1 : 1;
      }
      if (a.entity_id === b.entity_id) return 0;
      return a.entity_id < b.entity_id ? -1 : 1;
    });

    const hasMore = collected.length > input.limit;
    return {
      changes: collected.slice(0, input.limit),
      hasMore,
    };
  }

  private async applyCreate(
    definition: RowEntityDef,
    input: RowMutationInput,
    existing: SyncedRowBase | null,
  ): Promise<ApplyOutcome> {
    if (existing && !existing.isDeleted) {
      return this.conflict(input, existing, definition);
    }
    if (existing?.isDeleted) {
      // Revive only when base matches the tombstone version.
      if (input.baseSyncVersion !== existing.syncVersion) {
        return this.conflict(input, existing, definition);
      }
      return this.writeUpdate(definition, input, existing, {
        softDelete: false,
      });
    }

    if (input.baseSyncVersion !== 0) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'VALIDATION_FAILED',
          message: 'create requires base_sync_version 0',
        },
      };
    }

    const domain = definition.fromPayload(input.payload);
    const now = new Date();
    const syncVersion = 1;

    try {
      await withDraftNumberFallback(input.entityType, domain, (values) =>
        this.db.insert(definition.table).values({
          ...values,
          id: input.entityId,
          businessId: input.businessId,
          syncVersion,
          deviceId: input.deviceId,
          createdAt: now,
          updatedAt: now,
          isDeleted: false,
          deletedAt: null,
        } as never),
      );
    } catch (error) {
      return rowWriteFailure(input, error);
    }

    return this.accepted(input, syncVersion, now);
  }

  private async applyUpdate(
    definition: RowEntityDef,
    input: RowMutationInput,
    existing: SyncedRowBase | null,
  ): Promise<ApplyOutcome> {
    if (!existing) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'NOT_FOUND',
          message: 'Row not found',
        },
      };
    }
    if (existing.isDeleted) {
      if (input.baseSyncVersion !== existing.syncVersion) {
        return this.conflict(input, existing, definition);
      }
      return this.writeUpdate(definition, input, existing, {
        softDelete: false,
      });
    }
    if (input.baseSyncVersion !== existing.syncVersion) {
      return this.conflict(input, existing, definition);
    }
    return this.writeUpdate(definition, input, existing, { softDelete: false });
  }

  private async applyDelete(
    definition: RowEntityDef,
    input: RowMutationInput,
    existing: SyncedRowBase | null,
  ): Promise<ApplyOutcome> {
    if (!existing) {
      return this.accepted(input, 0, new Date());
    }
    if (existing.isDeleted) {
      // Idempotent soft-delete when version matches.
      if (input.baseSyncVersion !== existing.syncVersion) {
        return this.conflict(input, existing, definition);
      }
      return {
        status: 'accepted',
        result: {
          mutation_id: input.mutationId,
          kind: 'row',
          entity_type: input.entityType,
          entity_id: input.entityId,
          sync_version: existing.syncVersion,
          server_updated_at: existing.updatedAt.toISOString(),
        },
      };
    }
    if (input.baseSyncVersion !== existing.syncVersion) {
      return this.conflict(input, existing, definition);
    }
    return this.writeUpdate(definition, input, existing, { softDelete: true });
  }

  private async writeUpdate(
    definition: RowEntityDef,
    input: RowMutationInput,
    existing: SyncedRowBase,
    options: { softDelete: boolean },
  ): Promise<ApplyOutcome> {
    const domain = options.softDelete
      ? {}
      : definition.fromPayload(input.payload);
    const now = new Date();
    const syncVersion = existing.syncVersion + 1;

    let updated: unknown[];
    try {
      updated = await withDraftNumberFallback(
        input.entityType,
        domain,
        (values) =>
          this.db
            .update(definition.table)
            .set({
              ...values,
              syncVersion,
              deviceId: input.deviceId,
              updatedAt: now,
              ...(options.softDelete
                ? { isDeleted: true, deletedAt: now }
                : { isDeleted: false, deletedAt: null }),
            } as never)
            .where(
              and(
                eq(definition.businessId, input.businessId),
                eq(definition.id, input.entityId),
                // Compare-and-set: another device may have written between
                // the read above and this update.
                eq(definition.syncVersion, existing.syncVersion),
              ),
            )
            .returning({ id: definition.id }),
      );
    } catch (error) {
      return rowWriteFailure(input, error);
    }

    if (updated.length === 0) {
      const current = await this.findRow(
        definition,
        input.businessId,
        input.entityId,
      );
      return this.conflict(input, current ?? existing, definition);
    }

    return this.accepted(input, syncVersion, now);
  }

  private accepted(
    input: RowMutationInput,
    syncVersion: number,
    updatedAt: Date,
  ): ApplyOutcome {
    return {
      status: 'accepted',
      result: {
        mutation_id: input.mutationId,
        kind: 'row',
        entity_type: input.entityType,
        entity_id: input.entityId,
        sync_version: syncVersion,
        server_updated_at: updatedAt.toISOString(),
      },
    };
  }

  /** Gives "server wins" conflicts the row the client should fall back to. */
  private withServerRow(
    outcome: ApplyOutcome,
    definition: RowEntityDef,
    existing: SyncedRowBase | null,
  ): ApplyOutcome {
    if (
      outcome.status !== 'conflict' ||
      outcome.result.code !== 'DOCUMENT_ALREADY_FINALIZED' ||
      !existing
    ) {
      return outcome;
    }
    return {
      status: 'conflict',
      result: {
        ...outcome.result,
        server_sync_version: existing.syncVersion,
        server_payload: existing.isDeleted
          ? null
          : definition.toPayload(
              existing as unknown as Record<string, unknown>,
            ),
        server_updated_at: existing.updatedAt.toISOString(),
      },
    };
  }

  private conflict(
    input: RowMutationInput,
    existing: SyncedRowBase,
    definition: RowEntityDef,
  ): ApplyOutcome {
    const row = existing as unknown as Record<string, unknown>;
    return {
      status: 'conflict',
      result: {
        mutation_id: input.mutationId,
        code: 'CONFLICT',
        entity_type: input.entityType,
        entity_id: input.entityId,
        incoming_sync_version: input.baseSyncVersion,
        server_sync_version: existing.syncVersion,
        server_payload: existing.isDeleted ? null : definition.toPayload(row),
        server_updated_at: existing.updatedAt.toISOString(),
        suggested_resolution: 'retry_with_server_version',
        conflict_id: randomUUID(),
      },
    };
  }

  private async findRow(
    definition: RowEntityDef,
    businessId: string,
    entityId: string,
  ): Promise<SyncedRowBase | null> {
    const rows = await this.db
      .select()
      .from(definition.table)
      .where(
        and(eq(definition.businessId, businessId), eq(definition.id, entityId)),
      )
      .limit(1);

    const row = rows[0] as SyncedRowBase | undefined;
    return row ?? null;
  }

  /**
   * Rows after `(cursorUpdatedAt, cursorId)`.
   *
   * Cursors carry milliseconds while Postgres stores microseconds, so a row
   * counts as "at the cursor" for the whole millisecond. Comparing raw values
   * would redeliver the last row forever and could skip its neighbours.
   */
  private cursorCondition(
    definition: RowEntityDef,
    businessId: string,
    cursorUpdatedAt: Date,
    cursorId: string,
  ): SQL {
    const nextMillisecond = new Date(cursorUpdatedAt.getTime() + 1);
    return and(
      eq(definition.businessId, businessId),
      or(
        gte(definition.updatedAt, nextMillisecond),
        and(
          gte(definition.updatedAt, cursorUpdatedAt),
          lt(definition.updatedAt, nextMillisecond),
          gt(definition.id, cursorId),
        ),
      ),
    )!;
  }

  /** One round trip: which entities have anything past the cursor. */
  private async entitiesChangedSince(
    definitions: RowEntityDef[],
    businessId: string,
    cursorUpdatedAt: Date,
    cursorId: string,
  ): Promise<RowEntityDef[]> {
    if (definitions.length === 0) return [];

    const probes = definitions.map(
      (definition, index) =>
        sql`select ${sql.raw(String(index))}::int as entity_index where exists (select 1 from ${definition.table} where ${this.cursorCondition(definition, businessId, cursorUpdatedAt, cursorId)})`,
    );
    const rows = (await this.db.execute(
      sql.join(probes, sql` union all `),
    )) as unknown as Iterable<{ entity_index: number }>;

    const found = new Set(Array.from(rows, (row) => Number(row.entity_index)));
    return definitions.filter((_, index) => found.has(index));
  }

  private async listSince(
    definition: RowEntityDef,
    businessId: string,
    cursorUpdatedAt: Date,
    cursorId: string,
    limit: number,
  ): Promise<Array<SyncedRowBase & Record<string, unknown>>> {
    const rows = await this.db
      .select()
      .from(definition.table)
      .where(
        this.cursorCondition(definition, businessId, cursorUpdatedAt, cursorId),
      )
      .orderBy(
        sql`date_trunc('milliseconds', ${definition.updatedAt})`,
        asc(definition.id),
      )
      .limit(limit);

    return rows as Array<SyncedRowBase & Record<string, unknown>>;
  }

  private async guardSalesLineParentDraft(
    input: RowMutationInput,
    existing: SyncedRowBase | null,
  ): Promise<ApplyOutcome | null> {
    const payloadParentId = input.payload.sales_document_id;
    const existingParentId =
      existing && 'salesDocumentId' in existing
        ? (existing as { salesDocumentId?: string }).salesDocumentId
        : undefined;
    const parentId =
      typeof payloadParentId === 'string' ? payloadParentId : existingParentId;

    if (!parentId) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'VALIDATION_FAILED',
          message: 'sales_document_id is required for line mutations',
        },
      };
    }

    const [parent] = await this.db
      .select({
        status: salesDocuments.status,
        documentType: salesDocuments.documentType,
      })
      .from(salesDocuments)
      .where(
        and(
          eq(salesDocuments.id, parentId),
          eq(salesDocuments.businessId, input.businessId),
          // A device deletes the header first, then its lines.
          ...(input.operation === 'delete'
            ? []
            : [eq(salesDocuments.isDeleted, false)]),
        ),
      )
      .limit(1);

    if (!parent) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'NOT_FOUND',
          message: 'Parent sales document not found',
        },
      };
    }

    if (
      parent.documentType !== 'tax_invoice' &&
      parent.documentType !== 'sales_return' &&
      parent.documentType !== 'pos'
    ) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'VALIDATION_FAILED',
          message:
            'Only tax_invoice, sales_return, and pos line sync is supported',
        },
      };
    }

    if (parent.status !== 'draft') {
      return {
        status: 'conflict',
        result: {
          mutation_id: input.mutationId,
          code: 'DOCUMENT_ALREADY_FINALIZED',
          entity_type: input.entityType,
          entity_id: input.entityId,
          incoming_sync_version: input.baseSyncVersion,
          server_sync_version: input.baseSyncVersion,
          server_payload: null,
          server_updated_at: new Date().toISOString(),
          suggested_resolution: 'retry_with_server_version',
          conflict_id: randomUUID(),
        },
      };
    }

    return null;
  }

  private async guardPurchaseLineParentDraft(
    input: RowMutationInput,
    existing: SyncedRowBase | null,
  ): Promise<ApplyOutcome | null> {
    const payloadParentId = input.payload.purchase_document_id;
    const existingParentId =
      existing && 'purchaseDocumentId' in existing
        ? (existing as { purchaseDocumentId?: string }).purchaseDocumentId
        : undefined;
    const parentId =
      typeof payloadParentId === 'string' ? payloadParentId : existingParentId;

    if (!parentId) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'VALIDATION_FAILED',
          message: 'purchase_document_id is required for line mutations',
        },
      };
    }

    const [parent] = await this.db
      .select({
        status: purchaseDocuments.status,
        documentType: purchaseDocuments.documentType,
      })
      .from(purchaseDocuments)
      .where(
        and(
          eq(purchaseDocuments.id, parentId),
          eq(purchaseDocuments.businessId, input.businessId),
          // A device deletes the header first, then its lines.
          ...(input.operation === 'delete'
            ? []
            : [eq(purchaseDocuments.isDeleted, false)]),
        ),
      )
      .limit(1);

    if (!parent) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'NOT_FOUND',
          message: 'Parent purchase document not found',
        },
      };
    }

    if (
      parent.documentType !== 'purchase_bill' &&
      parent.documentType !== 'purchase_return'
    ) {
      return {
        status: 'error',
        result: {
          mutation_id: input.mutationId,
          code: 'VALIDATION_FAILED',
          message:
            'Only purchase_bill and purchase_return line sync is supported',
        },
      };
    }

    if (parent.status !== 'draft') {
      return {
        status: 'conflict',
        result: {
          mutation_id: input.mutationId,
          code: 'DOCUMENT_ALREADY_FINALIZED',
          entity_type: input.entityType,
          entity_id: input.entityId,
          incoming_sync_version: input.baseSyncVersion,
          server_sync_version: input.baseSyncVersion,
          server_payload: null,
          server_updated_at: new Date().toISOString(),
          suggested_resolution: 'retry_with_server_version',
          conflict_id: randomUUID(),
        },
      };
    }

    return null;
  }

  private toPullChange(
    definition: RowEntityDef,
    row: SyncedRowBase & Record<string, unknown>,
  ): PullChange {
    return {
      entity_type: definition.entityType,
      entity_id: row.id,
      sync_version: row.syncVersion,
      updated_at: row.updatedAt.toISOString(),
      is_deleted: row.isDeleted,
      deleted_at: row.deletedAt?.toISOString() ?? null,
      device_id: row.deviceId,
      payload: row.isDeleted ? null : definition.toPayload(row),
    };
  }
}
