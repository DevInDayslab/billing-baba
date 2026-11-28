import { getDb } from '../../../db/client';
import { integrationAuditEvents } from '../../../db/schema/integrations/tables';

export type IntegrationAuditActor =
  | 'user_jwt'
  | 'platform_hmac'
  | 'partner_hmac'
  | 'system';

export async function recordIntegrationAudit(input: {
  integrationId?: string | null;
  businessId: string;
  eventType: string;
  actor: IntegrationAuditActor;
  accountId?: string | null;
  correlationId?: string | null;
  metadata?: Record<string, unknown>;
}): Promise<void> {
  const db = getDb();
  if (!db) {
    return;
  }
  await db.insert(integrationAuditEvents).values({
    integrationId: input.integrationId ?? null,
    businessId: input.businessId,
    eventType: input.eventType,
    actor: input.actor,
    accountId: input.accountId ?? null,
    correlationId: input.correlationId ?? null,
    metadata: input.metadata ?? {},
  });
}
