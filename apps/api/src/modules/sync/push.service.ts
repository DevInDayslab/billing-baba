import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import type { BusinessAccessContext } from '../../shared/permissions/collaboration-permission.types';
import {
  canSyncCommand,
  canSyncRowMutation,
} from '../../shared/permissions/sync-permission.guard';
import {
  CommandAckRepository,
  hashCommandRequest,
} from './apply/command-ack.repository';
import { CommandApplier } from './apply/commands/command-applier';
import { MutationAckRepository } from './apply/mutation-ack.repository';
import { RowApplier } from './apply/row-applier';
import {
  isPullOnlyRowEntity,
  isRegisteredRowEntity,
} from './apply/row-entities';
import { rowWriteFailure } from './apply/row-errors';
import type { ApplyOutcome } from './apply/sync-apply.types';
import { SYNC_MAX_PUSH_MUTATIONS } from './sync.constants';
import { syncBatchTooLarge } from './sync.errors';
import type { PushBody } from './sync.schema';

export type PushProcessResult = {
  client_batch_id: string;
  server_time: string;
  accepted: unknown[];
  replayed: unknown[];
  conflicts: unknown[];
  errors: unknown[];
};

/**
 * Applies registered row mutations and supported command mutations.
 */
export class PushService {
  constructor(
    private readonly applier?: RowApplier,
    private readonly rowAcks?: MutationAckRepository,
    private readonly commandApplier?: CommandApplier,
    private readonly commandAcks?: CommandAckRepository,
  ) {}

  private getDeps(): {
    applier: RowApplier;
    rowAcks: MutationAckRepository;
    commandApplier: CommandApplier;
    commandAcks: CommandAckRepository;
  } {
    if (
      this.applier &&
      this.rowAcks &&
      this.commandApplier &&
      this.commandAcks
    ) {
      return {
        applier: this.applier,
        rowAcks: this.rowAcks,
        commandApplier: this.commandApplier,
        commandAcks: this.commandAcks,
      };
    }
    const db = getDb();
    if (!db) {
      throw new AppError('SERVER_BUSY', 'Database is not configured', 429);
    }
    return {
      applier: this.applier ?? new RowApplier(db),
      rowAcks: this.rowAcks ?? new MutationAckRepository(db),
      commandApplier: this.commandApplier ?? new CommandApplier(db),
      commandAcks: this.commandAcks ?? new CommandAckRepository(db),
    };
  }

  async process(
    businessId: string,
    body: PushBody,
    userId?: string,
    access?: BusinessAccessContext,
  ): Promise<PushProcessResult> {
    if (body.mutations.length > SYNC_MAX_PUSH_MUTATIONS) {
      throw syncBatchTooLarge(
        `Batch exceeds max_push_mutations (${SYNC_MAX_PUSH_MUTATIONS})`,
      );
    }

    const { applier, rowAcks, commandApplier, commandAcks } = this.getDeps();
    const accepted: unknown[] = [];
    const replayed: unknown[] = [];
    const conflicts: unknown[] = [];
    const errors: unknown[] = [];

    for (const mutation of body.mutations) {
      if (mutation.kind === 'command') {
        if (access && !canSyncCommand(access, mutation.command)) {
          errors.push({
            mutation_id: mutation.mutation_id,
            command_id: mutation.command_id,
            code: 'FORBIDDEN',
            message: 'Your role does not allow this command',
          });
          continue;
        }

        const requestHash = hashCommandRequest(
          mutation.command,
          mutation.payload,
        );
        const priorCommand = await commandAcks.find(
          businessId,
          mutation.command_id,
        );
        if (priorCommand) {
          if (priorCommand.requestHash !== requestHash) {
            errors.push({
              mutation_id: mutation.mutation_id,
              command_id: mutation.command_id,
              code: 'IDEMPOTENCY_PAYLOAD_MISMATCH',
              message: 'command_id was reused with a different payload',
            });
            continue;
          }
          replayed.push({
            mutation_id: mutation.mutation_id,
            kind: 'command',
            command: mutation.command,
            command_id: mutation.command_id,
            idempotent_replay: true,
            result: priorCommand.resultJson.result ?? priorCommand.resultJson,
          });
          continue;
        }

        let outcome: Awaited<ReturnType<CommandApplier['apply']>>;
        try {
          outcome = await commandApplier.apply({
            mutationId: mutation.mutation_id,
            command: mutation.command,
            commandId: mutation.command_id,
            payload: mutation.payload,
            deviceId: body.device_id,
            businessId,
            userId,
          });
        } catch (error) {
          // One broken mutation must not fail the whole batch.
          console.error(`[sync] command ${mutation.command} failed`, error);
          errors.push({
            mutation_id: mutation.mutation_id,
            command_id: mutation.command_id,
            code: 'INTERNAL_ERROR',
            message: 'The server could not complete this action',
          });
          continue;
        }

        if (outcome.status === 'accepted') {
          accepted.push(outcome.result);
        } else if (outcome.status === 'conflict') {
          conflicts.push(outcome.result);
        } else {
          errors.push(outcome.result);
        }
        continue;
      }

      const prior = await rowAcks.find(businessId, mutation.mutation_id);
      if (prior) {
        replayed.push({
          ...prior,
          idempotent_replay: true,
        });
        continue;
      }

      if (isPullOnlyRowEntity(mutation.entity_type)) {
        errors.push({
          mutation_id: mutation.mutation_id,
          code: 'PULL_ONLY_ENTITY',
          message: `Row entity_type '${mutation.entity_type}' is a server-derived projection and cannot be pushed; pull to receive updates`,
        });
        continue;
      }

      if (!isRegisteredRowEntity(mutation.entity_type)) {
        errors.push({
          mutation_id: mutation.mutation_id,
          code: 'NOT_IMPLEMENTED',
          message: `Row entity_type '${mutation.entity_type}' is not registered for sync`,
        });
        continue;
      }

      if (
        access &&
        !canSyncRowMutation(access, mutation.entity_type, mutation.operation)
      ) {
        errors.push({
          mutation_id: mutation.mutation_id,
          code: 'FORBIDDEN',
          message: 'Your role does not allow this sync mutation',
        });
        continue;
      }

      const rowInput = {
        mutationId: mutation.mutation_id,
        entityType: mutation.entity_type,
        entityId: mutation.entity_id,
        operation: mutation.operation,
        baseSyncVersion: mutation.base_sync_version,
        payload: mutation.payload,
        deviceId: body.device_id,
        businessId,
      };
      let outcome: ApplyOutcome;
      try {
        outcome = await applier.apply(rowInput);
      } catch (error) {
        outcome = rowWriteFailure(rowInput, error);
      }

      if (outcome.status === 'accepted') {
        accepted.push(outcome.result);
        await rowAcks.save({
          businessId,
          mutationId: mutation.mutation_id,
          kind: 'row',
          result: outcome.result,
        });
      } else if (outcome.status === 'conflict') {
        conflicts.push(outcome.result);
      } else {
        errors.push(outcome.result);
      }
    }

    return {
      client_batch_id: body.client_batch_id,
      server_time: new Date().toISOString(),
      accepted,
      replayed,
      conflicts,
      errors,
    };
  }
}
