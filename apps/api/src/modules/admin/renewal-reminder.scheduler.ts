import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb, type Database } from '../../db/client';
import type { NotificationService } from '../notifications/notification.service';
import { getSharedNotificationService } from '../notifications/notification-service.factory';
import { deliverRenewalReminder, indiaDay } from './admin.outreach.service';

import type { AdminActor } from './admin.types';
import { AdminRepository } from './admin.repository';

export type RenewalReminderSettings = {
  enabled: boolean;
  /** Days before expiry on which customers get a reminder, e.g. [7, 3, 1]. */
  daysBefore: number[];
  /** Earliest India hour (0-23) to send, so nobody is messaged at night. */
  sendFromHour: number;
};

const DEFAULT_SETTINGS: RenewalReminderSettings = {
  enabled: false,
  daysBefore: [7, 3, 1],
  sendFromHour: 10,
};

export async function loadRenewalReminderSettings(
  db: Database,
): Promise<RenewalReminderSettings> {
  const [r] = Array.from(
    (await db.execute(
      sql`select enabled, days_before, send_from_hour from renewal_reminder_settings where id = 'default'`,
    )) as unknown as ArrayLike<Row>,
  );
  if (!r) return DEFAULT_SETTINGS;
  return {
    enabled: Boolean(r.enabled),
    daysBefore: (r.days_before as number[]).map(Number),
    sendFromHour: Number(r.send_from_hour),
  };
}

export async function updateRenewalReminderSettings(
  db: Database,
  actor: AdminActor,
  patch: Partial<RenewalReminderSettings>,
): Promise<RenewalReminderSettings> {
  return db.transaction(async (tx) => {
    const t = tx as unknown as Database;
    const before = await loadRenewalReminderSettings(t);
    const next = { ...before, ...patch };
    next.daysBefore = [...new Set(next.daysBefore)].sort((a, b) => b - a);
    const days = sql.raw(`'{${next.daysBefore.join(',')}}'::int[]`);
    await t.execute(sql`
      insert into renewal_reminder_settings (id, enabled, days_before, send_from_hour, updated_at)
      values ('default', ${next.enabled}, ${days}, ${next.sendFromHour}, now())
      on conflict (id) do update set enabled = excluded.enabled, days_before = excluded.days_before,
        send_from_hour = excluded.send_from_hour, updated_at = now()`);
    await new AdminRepository(t).insertAudit(actor, {
      action: 'renewal_reminder_settings.update',
      resourceType: 'renewal_reminder_settings',
      summary: next.enabled
        ? `Automatic renewal reminders on (${next.daysBefore.join(', ')} days before, from ${next.sendFromHour}:00 IST)`
        : 'Automatic renewal reminders off',
      before: { ...before },
      after: { ...next },
    });
    return next;
  });
}

const CHECK_EVERY_MS = 60 * 60 * 1000;
const AUTO_NOTE_PREFIX = 'Automatic renewal reminder';

let timer: NodeJS.Timeout | null = null;
let startup: NodeJS.Timeout | null = null;
let running = false;

type Row = Record<string, unknown>;

/**
 * Sends today's automatic reminders. Licensed accounts (not Apple, which
 * renews itself) whose plan ends the set number of India days from today get the
 * approved WhatsApp template once, logged as a renewal contact. Accounts
 * already reminded today (by an admin or by this job) are skipped.
 */
export async function sendDueRenewalReminders(
  db: Database,
  notifications: NotificationService,
  log: Pick<FastifyInstance['log'], 'info' | 'warn'>,
  daysBefore: number[],
  now = new Date(),
): Promise<{ sent: number; failed: number }> {
  if (daysBefore.length === 0) return { sent: 0, failed: 0 };
  const today = indiaDay(now);
  const due = Array.from(
    (await db.execute(sql`
      select a.id, a.name, a.phone, a.current_plan, a.plan_expires_at
      from accounts a
      where a.current_plan <> 'no_plan' and a.plan_status = 'active'
        and a.plan_expires_at > ${now.toISOString()}::timestamptz
        and a.phone is not null and a.phone <> ''
        and ((a.plan_expires_at at time zone 'Asia/Kolkata')::date - ${today}::date)
            in (${sql.join(daysBefore.map((d) => sql`${d}`), sql`, `)})
        and not exists (
          select 1 from subscriptions s
          where s.account_id = a.id and s.status = 'active' and s.provider = 'apple')
        and not exists (
          select 1 from renewal_contacts c
          where c.account_id = a.id and c.channel = 'whatsapp'
            and (c.created_at at time zone 'Asia/Kolkata')::date = ${today}::date
            and (c.note like 'Renewal reminder sent%' or c.note like ${`${AUTO_NOTE_PREFIX}%`}))
      order by a.plan_expires_at
      limit 500`)) as unknown as ArrayLike<Row>,
  );

  let sent = 0;
  let failed = 0;
  for (const a of due) {
    const accountId = String(a.id);
    try {
      const { expiry } = await deliverRenewalReminder(notifications, {
        accountId,
        phone: String(a.phone),
        name: a.name as string | null,
        plan: String(a.current_plan),
        expiresAt: new Date(a.plan_expires_at as string),
      });
      await db.execute(sql`
        insert into renewal_contacts (account_id, admin_user_id, admin_name, channel, outcome, note)
        values (${accountId}::uuid, null, 'Automatic', 'whatsapp', 'other',
                ${`${AUTO_NOTE_PREFIX} sent on WhatsApp (expires ${expiry}).`})`);
      sent++;
    } catch (error) {
      failed++;
      log.warn({ accountId, err: error }, 'Automatic renewal reminder failed');
      // Not configured: every other send would fail the same way.
      if ((error as { code?: string }).code === 'REMINDER_NOT_CONFIGURED') break;
    }
  }
  if (sent || failed) log.info({ sent, failed }, 'Automatic renewal reminders');
  return { sent, failed };
}

export function startRenewalReminderScheduler(
  app: FastifyInstance,
  config: AppConfig,
): void {
  if (timer || startup) return;
  const run = async () => {
    const db = getDb();
    const hour = Number(
      new Date().toLocaleString('en-GB', {
        hour: '2-digit',
        hour12: false,
        timeZone: 'Asia/Kolkata',
      }),
    );
    if (!db || running) return;
    running = true;
    try {
      const settings = await loadRenewalReminderSettings(
        db as unknown as Database,
      );
      if (!settings.enabled || hour < settings.sendFromHour) return;
      await sendDueRenewalReminders(
        db as unknown as Database,
        getSharedNotificationService(config),
        app.log,
        settings.daysBefore,
      );
    } catch (error) {
      app.log.error(error, 'Automatic renewal reminder job failed');
    } finally {
      running = false;
    }
  };
  startup = setTimeout(() => void run(), 60_000);
  timer = setInterval(() => void run(), CHECK_EVERY_MS);
  app.log.info('Renewal reminder scheduler started (on/off is set in the admin panel)');
}

export function stopRenewalReminderScheduler(): void {
  if (startup) clearTimeout(startup);
  if (timer) clearInterval(timer);
  startup = null;
  timer = null;
}
