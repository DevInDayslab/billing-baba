import type { CommandHandler } from './command.types';
import { RecycleBinLifecycleService } from '../../../recycle-bin/recycle-bin-lifecycle.service';
import {
  lifecycleAccepted,
  resolveAccountId,
  validationError,
} from './transaction-lifecycle.shared';
import { transactionLifecyclePayloadSchema } from './transaction-lifecycle.schema';

export const restoreTransactionHandler: CommandHandler = async (db, input) => {
  const parsed = transactionLifecyclePayloadSchema.safeParse(input.payload);
  if (!parsed.success) {
    return validationError(
      input,
      parsed.error.issues[0]?.message ?? 'Invalid restore_transaction payload',
    );
  }
  const { entity_type: entityType, entity_id: entityId } = parsed.data;

  const lifecycle = new RecycleBinLifecycleService();
  const accountId = await resolveAccountId(db, input.businessId, input.userId);

  const state = await lifecycle.getEntityState(
    entityType,
    input.businessId,
    entityId,
  );
  // Already restored (retry, or restored from another device).
  if (state === 'active') {
    return lifecycleAccepted(input, entityType, entityId, 'noop');
  }
  if (state === 'missing') {
    return validationError(
      input,
      'Transaction no longer exists (it was permanently deleted)',
    );
  }

  await lifecycle.restoreEntity(
    entityType,
    {
      businessId: input.businessId,
      accountId,
      userId: input.userId,
    },
    entityId,
  );

  return lifecycleAccepted(input, entityType, entityId, 'restored');
};
