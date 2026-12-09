import { and, desc, eq, gt, sql } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { aiPendingActions } from '../../../db/schema/whatsapp/tables';
import type {
  ActionKind,
  ActionPayload,
  PendingAction,
  PendingActionStore,
} from './types';

const TTL_MS = 10 * 60_000;

function toAction(row: typeof aiPendingActions.$inferSelect): PendingAction {
  return {
    id: row.id,
    phoneE164: row.phoneE164,
    accountId: row.accountId,
    businessId: row.businessId,
    kind: row.kind as ActionKind,
    payload: row.payload as ActionPayload,
    previewText: row.previewText,
    status: row.status as PendingAction['status'],
    result: (row.result ?? null) as Record<string, unknown> | null,
    expiresAt: row.expiresAt,
  };
}

export class DbPendingActionStore implements PendingActionStore {
  constructor(private readonly db: Database) {}

  async create(input: Omit<PendingAction, 'id' | 'status' | 'result'>) {
    return this.db.transaction(async (tx) => {
      // One live action per phone number.
      await tx
        .update(aiPendingActions)
        .set({ status: 'cancelled', updatedAt: new Date() })
        .where(
          and(
            eq(aiPendingActions.phoneE164, input.phoneE164),
            eq(aiPendingActions.status, 'pending'),
          ),
        );
      const [row] = await tx
        .insert(aiPendingActions)
        .values({
          phoneE164: input.phoneE164,
          accountId: input.accountId,
          businessId: input.businessId,
          kind: input.kind,
          payload: input.payload,
          previewText: input.previewText,
          expiresAt: input.expiresAt ?? new Date(Date.now() + TTL_MS),
        })
        .returning();
      if (!row) throw new Error('Failed to store pending action');
      return toAction(row);
    });
  }

  async findLatestPending(phoneE164: string, now: Date) {
    const [row] = await this.db
      .select()
      .from(aiPendingActions)
      .where(
        and(
          eq(aiPendingActions.phoneE164, phoneE164),
          eq(aiPendingActions.status, 'pending'),
          gt(aiPendingActions.expiresAt, now),
        ),
      )
      .orderBy(desc(aiPendingActions.createdAt))
      .limit(1);
    return row ? toAction(row) : null;
  }

  async claim(id: string) {
    const rows = await this.db
      .update(aiPendingActions)
      .set({ status: 'executing', updatedAt: new Date() })
      .where(
        and(
          eq(aiPendingActions.id, id),
          eq(aiPendingActions.status, 'pending'),
        ),
      )
      .returning({ id: aiPendingActions.id });
    return rows.length === 1;
  }

  async complete(id: string, result: Record<string, unknown>) {
    await this.db
      .update(aiPendingActions)
      .set({ status: 'done', result, updatedAt: new Date() })
      .where(eq(aiPendingActions.id, id));
  }

  async fail(id: string, error: string) {
    await this.db
      .update(aiPendingActions)
      .set({
        status: 'failed',
        error: error.slice(0, 500),
        updatedAt: new Date(),
      })
      .where(eq(aiPendingActions.id, id));
  }

  async cancel(id: string) {
    await this.db
      .update(aiPendingActions)
      .set({ status: 'cancelled', updatedAt: new Date() })
      .where(
        and(
          eq(aiPendingActions.id, id),
          sql`${aiPendingActions.status} in ('pending','executing')`,
        ),
      );
  }
}
