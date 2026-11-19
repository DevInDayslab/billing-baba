import { and, eq, lte, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { partyReminderSchedules } from '../../db/schema/notifications/tables';
import type { UpsertPartyReminderScheduleBody } from './party-reminder-schedule.schema';

export type PartyReminderScheduleRow = typeof partyReminderSchedules.$inferSelect;

export class PartyReminderScheduleRepository {
  constructor(private readonly db: Database) {}

  async listForBusiness(businessId: string): Promise<PartyReminderScheduleRow[]> {
    return this.db
      .select()
      .from(partyReminderSchedules)
      .where(eq(partyReminderSchedules.businessId, businessId));
  }

  async findForParty(
    businessId: string,
    partyId: string,
  ): Promise<PartyReminderScheduleRow | null> {
    const [row] = await this.db
      .select()
      .from(partyReminderSchedules)
      .where(
        and(
          eq(partyReminderSchedules.businessId, businessId),
          eq(partyReminderSchedules.partyId, partyId),
        ),
      )
      .limit(1);
    return row ?? null;
  }

  async listDue(before: Date): Promise<PartyReminderScheduleRow[]> {
    return this.db
      .select()
      .from(partyReminderSchedules)
      .where(lte(partyReminderSchedules.nextReminderAt, before));
  }

  async listOwnerCopyDue(
    before: Date,
    copyWindowStart: Date,
  ): Promise<PartyReminderScheduleRow[]> {
    return this.db
      .select()
      .from(partyReminderSchedules)
      .where(
        and(
          eq(partyReminderSchedules.sendCopyToMyself, true),
          sql`${partyReminderSchedules.ownerCopyNotifiedAt} IS NULL`,
          lte(partyReminderSchedules.nextReminderAt, before),
          sql`${partyReminderSchedules.nextReminderAt} > ${copyWindowStart}`,
        ),
      );
  }

  async upsert(
    businessId: string,
    partyId: string,
    accountId: string,
    body: UpsertPartyReminderScheduleBody,
  ): Promise<PartyReminderScheduleRow> {
    const nextAt = new Date(body.next_reminder_at);
    const existing = await this.findForParty(businessId, partyId);

    if (existing) {
      const [row] = await this.db
        .update(partyReminderSchedules)
        .set({
          frequency: body.frequency,
          customIntervalDays: body.custom_interval_days ?? null,
          nextReminderAt: nextAt,
          sendCopyToMyself: body.send_copy_to_myself ?? false,
          ownerCopyNotifiedAt: null,
          updatedAt: new Date(),
        })
        .where(eq(partyReminderSchedules.id, existing.id))
        .returning();
      return row!;
    }

    const [row] = await this.db
      .insert(partyReminderSchedules)
      .values({
        businessId,
        partyId,
        frequency: body.frequency,
        customIntervalDays: body.custom_interval_days ?? null,
        nextReminderAt: nextAt,
        sendCopyToMyself: body.send_copy_to_myself ?? false,
        createdByAccountId: accountId,
      })
      .returning();
    return row!;
  }

  async deleteForParty(businessId: string, partyId: string): Promise<void> {
    await this.db
      .delete(partyReminderSchedules)
      .where(
        and(
          eq(partyReminderSchedules.businessId, businessId),
          eq(partyReminderSchedules.partyId, partyId),
        ),
      );
  }

  async advanceOrDelete(row: PartyReminderScheduleRow): Promise<void> {
    if (row.frequency === 'once') {
      await this.db
        .delete(partyReminderSchedules)
        .where(eq(partyReminderSchedules.id, row.id));
      return;
    }

    const next = computeNextReminderAt(row);
    await this.db
      .update(partyReminderSchedules)
      .set({
        nextReminderAt: next,
        ownerCopyNotifiedAt: null,
        updatedAt: new Date(),
      })
      .where(eq(partyReminderSchedules.id, row.id));
  }

  async markOwnerCopyNotified(rowId: string): Promise<void> {
    await this.db
      .update(partyReminderSchedules)
      .set({
        ownerCopyNotifiedAt: new Date(),
        updatedAt: new Date(),
      })
      .where(eq(partyReminderSchedules.id, rowId));
  }
}

export function computeNextReminderAt(row: PartyReminderScheduleRow): Date {
  const base = row.nextReminderAt;
  const next = new Date(base);
  switch (row.frequency) {
    case 'daily':
      next.setDate(next.getDate() + 1);
      break;
    case 'weekly':
      next.setDate(next.getDate() + 7);
      break;
    case 'monthly':
      next.setMonth(next.getMonth() + 1);
      break;
    case 'custom':
      next.setDate(next.getDate() + (row.customIntervalDays ?? 7));
      break;
    default:
      next.setDate(next.getDate() + 7);
  }
  return next;
}