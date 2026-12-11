import { and, eq } from 'drizzle-orm';
import type { Database } from '../../../../db/client';
import { users } from '../../../../db/schema';
import { AppError } from '../../../../shared/errors/app-error';
import type {
  CommandApplyOutcome,
  CommandHandler,
  CommandMutationInput,
} from './command.types';

export function validationError(
  input: CommandMutationInput,
  message: string,
): CommandApplyOutcome {
  return {
    status: 'error',
    result: {
      mutation_id: input.mutationId,
      code: 'VALIDATION_FAILED',
      message,
    },
  };
}

export async function resolveAccountId(
  db: Database,
  businessId: string,
  userId?: string,
): Promise<string> {
  if (!userId) {
    throw new AppError('UNAUTHORIZED', 'User context required', 401);
  }
  const [row] = await db
    .select({ accountId: users.accountId })
    .from(users)
    .where(and(eq(users.id, userId), eq(users.businessId, businessId)))
    .limit(1);
  if (!row?.accountId) {
    throw new AppError('FORBIDDEN', 'User not found for business', 403);
  }
  return row.accountId;
}

export function lifecycleAccepted(
  input: CommandMutationInput,
  entityType: string,
  entityId: string,
  action: 'deleted' | 'restored' | 'purged' | 'noop',
): CommandApplyOutcome {
  return {
    status: 'accepted',
    result: {
      mutation_id: input.mutationId,
      kind: 'command',
      command: input.command,
      command_id: input.commandId,
      sync_version: 0,
      server_updated_at: new Date().toISOString(),
      result: { entity_type: entityType, entity_id: entityId, action },
    },
  };
}
