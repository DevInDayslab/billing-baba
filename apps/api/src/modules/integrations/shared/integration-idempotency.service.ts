import { and, eq } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import { integrationIdempotencyKeys } from '../../../db/schema/integrations/tables';
import crypto from 'node:crypto';

export async function findIdempotentResponse<T>(
  scope: string,
  idempotencyKey: string,
  requestHash: string,
): Promise<T | null> {
  const db = getDb();
  if (!db) {
    return null;
  }
  const [row] = await db
    .select()
    .from(integrationIdempotencyKeys)
    .where(
      and(
        eq(integrationIdempotencyKeys.scope, scope),
        eq(integrationIdempotencyKeys.idempotencyKey, idempotencyKey),
      ),
    )
    .limit(1);
  if (!row) {
    return null;
  }
  if (row.requestHash !== requestHash) {
    return null;
  }
  return row.responseJson as T;
}

export async function storeIdempotentResponse(input: {
  scope: string;
  idempotencyKey: string;
  requestHash: string;
  response: unknown;
  businessId?: string;
  integrationId?: string;
}): Promise<void> {
  const db = getDb();
  if (!db) {
    return;
  }
  await db
    .insert(integrationIdempotencyKeys)
    .values({
      scope: input.scope,
      idempotencyKey: input.idempotencyKey,
      requestHash: input.requestHash,
      responseJson: input.response,
      businessId: input.businessId ?? null,
      integrationId: input.integrationId ?? null,
    })
    .onConflictDoNothing();
}

export function hashRequestBody(body: unknown): string {
  return crypto
    .createHash('sha256')
    .update(JSON.stringify(body))
    .digest('hex');
}
