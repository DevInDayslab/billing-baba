import { beforeEach, describe, expect, mock, test } from 'bun:test';

type State = 'missing' | 'active' | 'deleted';

let state: State = 'deleted';
const calls: string[] = [];

mock.module(
  '../../../src/modules/recycle-bin/recycle-bin-lifecycle.service',
  () => ({
    RecycleBinLifecycleService: class {
      async getEntityState() {
        return state;
      }
      async deleteEntity() {
        calls.push('delete');
      }
      async restoreEntity() {
        calls.push('restore');
      }
      async purgeEntity() {
        calls.push('purge');
      }
    },
  }),
);

const { deleteTransactionHandler } = await import(
  '../../../src/modules/sync/apply/commands/delete-transaction.handler'
);
const { restoreTransactionHandler } = await import(
  '../../../src/modules/sync/apply/commands/restore-transaction.handler'
);
const { purgeTransactionHandler } = await import(
  '../../../src/modules/sync/apply/commands/purge-transaction.handler'
);
const { getCommandHandler } = await import(
  '../../../src/modules/sync/apply/commands/command-registry'
);

const ENTITY_ID = '550e8400-e29b-41d4-a716-446655440000';

// The handlers only touch the db to resolve the caller's account.
const db = {
  select: () => ({
    from: () => ({
      where: () => ({
        limit: async () => [{ accountId: 'acct-1' }],
      }),
    }),
  }),
} as never;

function input(command: string) {
  return {
    mutationId: 'm1',
    commandId: 'c1',
    command,
    businessId: 'biz-1',
    userId: 'user-1',
    payload: { entity_type: 'expense', entity_id: ENTITY_ID },
  } as never;
}

type Outcome = { status: string; result: { result?: { action?: string } } };

async function run(
  handler: typeof deleteTransactionHandler,
  command: string,
): Promise<Outcome> {
  return (await handler(db, input(command))) as unknown as Outcome;
}

describe('recycle bin sync commands', () => {
  beforeEach(() => {
    calls.length = 0;
  });

  test('purge_transaction is registered', () => {
    expect(getCommandHandler('purge_transaction')).toBeDefined();
  });

  test('delete is a no-op when the item is already in the bin', async () => {
    state = 'deleted';
    const out = await run(deleteTransactionHandler, 'delete_transaction');
    expect(out.status).toBe('accepted');
    expect(out.result.result?.action).toBe('noop');
    expect(calls).toEqual([]);
  });

  test('delete runs for a live item', async () => {
    state = 'active';
    const out = await run(deleteTransactionHandler, 'delete_transaction');
    expect(out.result.result?.action).toBe('deleted');
    expect(calls).toEqual(['delete']);
  });

  test('restore is a no-op when already restored, an error when gone', async () => {
    state = 'active';
    let out = await run(restoreTransactionHandler, 'restore_transaction');
    expect(out.status).toBe('accepted');
    expect(out.result.result?.action).toBe('noop');

    state = 'missing';
    out = await run(restoreTransactionHandler, 'restore_transaction');
    expect(out.status).toBe('error');

    state = 'deleted';
    out = await run(restoreTransactionHandler, 'restore_transaction');
    expect(out.result.result?.action).toBe('restored');
    expect(calls).toEqual(['restore']);
  });

  test('purge is a no-op when gone and refuses live items', async () => {
    state = 'missing';
    let out = await run(purgeTransactionHandler, 'purge_transaction');
    expect(out.status).toBe('accepted');
    expect(out.result.result?.action).toBe('noop');

    state = 'active';
    out = await run(purgeTransactionHandler, 'purge_transaction');
    expect(out.status).toBe('error');

    state = 'deleted';
    out = await run(purgeTransactionHandler, 'purge_transaction');
    expect(out.result.result?.action).toBe('purged');
    expect(calls).toEqual(['purge']);
  });
});
