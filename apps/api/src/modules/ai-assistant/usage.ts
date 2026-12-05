import { and, eq, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { aiAuditLog, aiUsage } from '../../db/schema/whatsapp/tables';
import type { AuditEvent } from './tool-registry';

export type TurnUsage = {
  inputTokens: number;
  outputTokens: number;
  llmCalls: number;
};

export interface UsageStore {
  record(accountId: string, usage: TurnUsage): Promise<void>;
  /** Input + output tokens used by the account today (UTC). */
  tokensToday(accountId: string): Promise<number>;
}

export interface AuditStore {
  record(event: AuditEvent): Promise<void>;
}

const utcDay = (d = new Date()) => d.toISOString().slice(0, 10);

export class DbUsageStore implements UsageStore {
  constructor(private readonly db: Database) {}

  async record(accountId: string, u: TurnUsage) {
    await this.db
      .insert(aiUsage)
      .values({
        accountId,
        day: utcDay(),
        turns: 1,
        llmCalls: u.llmCalls,
        inputTokens: u.inputTokens,
        outputTokens: u.outputTokens,
      })
      .onConflictDoUpdate({
        target: [aiUsage.accountId, aiUsage.day],
        set: {
          turns: sql`${aiUsage.turns} + 1`,
          llmCalls: sql`${aiUsage.llmCalls} + ${u.llmCalls}`,
          inputTokens: sql`${aiUsage.inputTokens} + ${u.inputTokens}`,
          outputTokens: sql`${aiUsage.outputTokens} + ${u.outputTokens}`,
          updatedAt: new Date(),
        },
      });
  }

  async tokensToday(accountId: string) {
    const [row] = await this.db
      .select({ i: aiUsage.inputTokens, o: aiUsage.outputTokens })
      .from(aiUsage)
      .where(and(eq(aiUsage.accountId, accountId), eq(aiUsage.day, utcDay())))
      .limit(1);
    return row ? row.i + row.o : 0;
  }
}

export class DbAuditStore implements AuditStore {
  constructor(private readonly db: Database) {}

  async record(event: AuditEvent) {
    await this.db.insert(aiAuditLog).values({
      accountId: event.accountId,
      businessId: event.businessId,
      tool: event.tool,
      ok: event.ok,
      errorCode: event.errorCode ?? null,
    });
  }
}
