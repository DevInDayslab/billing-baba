import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { InvoiceShareService } from '../invoice-share/invoice-share.service';
import type { PartyReminderScheduleRow } from './party-reminder-schedule.repository';
import {
  PartyReminderScheduleRepository,
  computeNextReminderAt,
} from './party-reminder-schedule.repository';
import type {
  PartyReminderScheduleDto,
  UpsertPartyReminderScheduleBody,
} from './party-reminder-schedule.schema';

function toDto(row: PartyReminderScheduleRow): PartyReminderScheduleDto {
  return {
    party_id: row.partyId,
    frequency: row.frequency as PartyReminderScheduleDto['frequency'],
    custom_interval_days: row.customIntervalDays,
    next_reminder_at: row.nextReminderAt.toISOString(),
    send_copy_to_myself: row.sendCopyToMyself,
  };
}

export class PartyReminderScheduleService {
  constructor(
    private readonly repository: PartyReminderScheduleRepository,
    private readonly invoiceShare: InvoiceShareService,
  ) {}

  static fromConfig(config: AppConfig): PartyReminderScheduleService {
    const db = getDb();
    if (!db) {
      throw new AppError(
        'DATABASE_NOT_CONFIGURED',
        'Database is not configured',
        503,
      );
    }
    return new PartyReminderScheduleService(
      new PartyReminderScheduleRepository(db),
      new InvoiceShareService(config),
    );
  }

  async list(businessId: string): Promise<PartyReminderScheduleDto[]> {
    const rows = await this.repository.listForBusiness(businessId);
    return rows.map(toDto);
  }

  async get(
    businessId: string,
    partyId: string,
  ): Promise<PartyReminderScheduleDto | null> {
    const row = await this.repository.findForParty(businessId, partyId);
    return row ? toDto(row) : null;
  }

  async upsert(
    businessId: string,
    partyId: string,
    accountId: string,
    body: UpsertPartyReminderScheduleBody,
  ): Promise<PartyReminderScheduleDto> {
    const row = await this.repository.upsert(
      businessId,
      partyId,
      accountId,
      body,
    );
    return toDto(row);
  }

  async delete(businessId: string, partyId: string): Promise<void> {
    await this.repository.deleteForParty(businessId, partyId);
  }

  /** Cron: dispatch due party payment reminders via Twilio. */
  async processDueReminders(now = new Date()): Promise<number> {
    const due = await this.repository.listDue(now);
    let sent = 0;

    for (const row of due) {
      const accountId = row.createdByAccountId;
      if (!accountId) continue;

      try {
        const result = await this.invoiceShare.notifyPaymentReminder(
          row.businessId,
          accountId,
          { partyId: row.partyId },
        );
        if (result.notified) {
          sent += 1;
        }
        await this.repository.advanceOrDelete(row);
      } catch {
        // Skip failed rows until next run; do not advance schedule on hard failure.
      }
    }

    return sent;
  }

  async previewNextAt(
    body: UpsertPartyReminderScheduleBody,
  ): Promise<string> {
    const mockRow = {
      frequency: body.frequency,
      customIntervalDays: body.custom_interval_days ?? null,
      nextReminderAt: new Date(body.next_reminder_at),
    } as PartyReminderScheduleRow;
    return computeNextReminderAt(mockRow).toISOString();
  }
}