import { and, desc, eq, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { waJobs, waMessages } from '../../db/schema/whatsapp/tables';
import type { InboundWhatsAppMessage } from './twilio-webhook';

export type ClaimedJob = {
  jobId: string;
  messageId: string;
  phoneE164: string;
  attempts: number;
};

export type StoredMessage = {
  id: string;
  phoneE164: string;
  body: string | null;
  numMedia: number;
  mediaJson: unknown;
};

/** Persistence used by the webhook and the worker (interface so tests can fake it). */
export interface WhatsAppStore {
  /** Stores the message and enqueues a job. Returns false when it was already received (webhook retry). */
  recordInbound(message: InboundWhatsAppMessage): Promise<boolean>;
  recordOutbound(input: {
    providerMessageId: string;
    phoneE164: string;
    body: string;
  }): Promise<void>;
  updateStatus(
    providerMessageId: string,
    status: string,
    errorCode: string | null,
  ): Promise<void>;
  /** Last text messages with this number (oldest first), excluding one message id. */
  getRecentTurns(
    phoneE164: string,
    limit: number,
    excludeMessageId?: string,
  ): Promise<{ direction: 'inbound' | 'outbound'; body: string }[]>;
  /** Keeps what a voice note said (or a short note about a file) so later turns have the context. */
  setInboundBody?(messageId: string, body: string): Promise<void>;
  claimNextJob(): Promise<ClaimedJob | null>;
  getMessage(messageId: string): Promise<StoredMessage | null>;
  completeJob(jobId: string): Promise<void>;
  /** Re-queues with backoff, or marks failed once `maxAttempts` is reached. */
  failJob(
    jobId: string,
    attempts: number,
    maxAttempts: number,
    error: string,
  ): Promise<void>;
  /** Puts jobs abandoned by a crashed worker back in the queue. */
  recoverStuckJobs(olderThanMs: number): Promise<number>;
}

export class WhatsAppRepository implements WhatsAppStore {
  constructor(private readonly db: Database) {}

  async recordInbound(message: InboundWhatsAppMessage): Promise<boolean> {
    return this.db.transaction(async (tx) => {
      const inserted = await tx
        .insert(waMessages)
        .values({
          providerMessageId: message.messageSid,
          direction: 'inbound',
          phoneE164: message.phoneE164,
          body: message.body,
          numMedia: message.numMedia,
          mediaJson: message.media.length ? message.media : null,
          status: 'received',
        })
        .onConflictDoNothing({ target: waMessages.providerMessageId })
        .returning({ id: waMessages.id });

      const row = inserted[0];
      if (!row) return false;

      await tx.insert(waJobs).values({
        kind: 'inbound_message',
        messageId: row.id,
        phoneE164: message.phoneE164,
      });
      return true;
    });
  }

  async recordOutbound(input: {
    providerMessageId: string;
    phoneE164: string;
    body: string;
  }): Promise<void> {
    await this.db
      .insert(waMessages)
      .values({
        providerMessageId: input.providerMessageId,
        direction: 'outbound',
        phoneE164: input.phoneE164,
        body: input.body,
        status: 'sent',
      })
      .onConflictDoNothing({ target: waMessages.providerMessageId });
  }

  async updateStatus(
    providerMessageId: string,
    status: string,
    errorCode: string | null,
  ): Promise<void> {
    await this.db
      .update(waMessages)
      .set({ status, errorCode, updatedAt: new Date() })
      .where(eq(waMessages.providerMessageId, providerMessageId));
  }

  /**
   * Claims the oldest runnable job whose phone number has no job in flight and
   * no older job still waiting, so one person's messages are handled strictly
   * in order and never in parallel. `SKIP LOCKED` keeps multiple workers safe.
   */
  async claimNextJob(): Promise<ClaimedJob | null> {
    const rows = await this.db.execute(sql`
      UPDATE wa_jobs SET
        status = 'processing',
        locked_at = now(),
        attempts = attempts + 1,
        updated_at = now()
      WHERE id = (
        SELECT j.id FROM wa_jobs j
        WHERE j.status = 'pending'
          AND j.run_at <= now()
          AND NOT EXISTS (
            SELECT 1 FROM wa_jobs p
            WHERE p.phone_e164 = j.phone_e164
              AND p.id <> j.id
              AND (
                p.status = 'processing'
                OR (p.status = 'pending' AND p.created_at < j.created_at)
              )
          )
        ORDER BY j.created_at
        LIMIT 1
        FOR UPDATE SKIP LOCKED
      )
      RETURNING id, message_id, phone_e164, attempts
    `);
    const row = (rows as unknown as Record<string, unknown>[])[0];
    if (!row) return null;
    return {
      jobId: String(row.id),
      messageId: String(row.message_id),
      phoneE164: String(row.phone_e164),
      attempts: Number(row.attempts),
    };
  }

  async getRecentTurns(
    phoneE164: string,
    limit: number,
    excludeMessageId?: string,
  ): Promise<{ direction: 'inbound' | 'outbound'; body: string }[]> {
    const rows = await this.db
      .select({
        id: waMessages.id,
        direction: waMessages.direction,
        body: waMessages.body,
      })
      .from(waMessages)
      .where(eq(waMessages.phoneE164, phoneE164))
      .orderBy(desc(waMessages.createdAt))
      .limit(limit + 1);
    return rows
      .filter((r) => r.id !== excludeMessageId && r.body)
      .slice(0, limit)
      .reverse()
      .map((r) => ({
        direction: r.direction === 'outbound' ? 'outbound' : 'inbound',
        body: r.body as string,
      }));
  }

  async setInboundBody(messageId: string, body: string): Promise<void> {
    await this.db
      .update(waMessages)
      .set({ body: body.slice(0, 1000) })
      .where(eq(waMessages.id, messageId));
  }

  async getMessage(messageId: string): Promise<StoredMessage | null> {
    const [row] = await this.db
      .select({
        id: waMessages.id,
        phoneE164: waMessages.phoneE164,
        body: waMessages.body,
        numMedia: waMessages.numMedia,
        mediaJson: waMessages.mediaJson,
      })
      .from(waMessages)
      .where(eq(waMessages.id, messageId))
      .limit(1);
    return row ?? null;
  }

  async completeJob(jobId: string): Promise<void> {
    await this.db
      .update(waJobs)
      .set({ status: 'done', lockedAt: null, updatedAt: new Date() })
      .where(eq(waJobs.id, jobId));
  }

  async failJob(
    jobId: string,
    attempts: number,
    maxAttempts: number,
    error: string,
  ): Promise<void> {
    const exhausted = attempts >= maxAttempts;
    // 5s, 20s, 45s … so a flaky dependency is not hammered.
    const backoffMs = attempts * attempts * 5_000;
    await this.db
      .update(waJobs)
      .set({
        status: exhausted ? 'failed' : 'pending',
        lockedAt: null,
        lastError: error.slice(0, 500),
        runAt: new Date(Date.now() + (exhausted ? 0 : backoffMs)),
        updatedAt: new Date(),
      })
      .where(eq(waJobs.id, jobId));
  }

  async recoverStuckJobs(olderThanMs: number): Promise<number> {
    const cutoff = new Date(Date.now() - olderThanMs);
    const rows = await this.db
      .update(waJobs)
      .set({ status: 'pending', lockedAt: null, updatedAt: new Date() })
      .where(
        and(
          eq(waJobs.status, 'processing'),
          sql`${waJobs.lockedAt} < ${cutoff.toISOString()}`,
        ),
      )
      .returning({ id: waJobs.id });
    return rows.length;
  }
}
