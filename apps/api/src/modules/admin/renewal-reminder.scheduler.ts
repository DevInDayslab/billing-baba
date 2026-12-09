import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb, type Database } from '../../db/client';
import type { NotificationService } from '../notifications/notification.service';
import { getSharedNotificationService } from '../notifications/notification-service.factory';
import { deliverRenewalReminder, indiaDay } from './admin.outreach.service';

/** Days before expiry on which customers get an automatic reminder. */
export const REMINDER_DAYS_BEFORE = [7, 3, 1] as const;
/** Earliest India hour to send, so nobody is woken up at night. */
const SEND_FROM_HOUR_IST = 10;
const CHECK_EVERY_MS = 60 * 60 * 1000;
const AUTO_NOTE_PREFIX = 'Automatic renewal reminder';

let timer: NodeJS.Timeout | null = null;
let startup: NodeJS.Timeout | null = null;
let running = false;

type Row = Record<string, unknown>;

/**
 * Sends today's automatic reminders. Licensed accounts (not Apple, which
 * renews itself) whose plan ends 7, 3 or 1 India days from today get the
 * approved WhatsApp template once, logged as a renewal contact. Accounts
 * already reminded today (by an admin or by this job) are skipped.
 */
export async function sendDueRenewalReminders(
  db: Database,
  notifications: NotificationService,
  log: Pick<FastifyInstance['log'], 'info' | 'warn'>,
  now = new Date(),
): Promise<{ sent: number; failed: number }> {
  const today = indiaDay(now);
  const due = Array.from(
    (await db.execute(sql`
      select a.id, a.name, a.phone, a.current_plan, a.plan_expires_at
      from accounts a
      where a.current_plan <> 'no_plan' and a.plan_status = 'active'
        and a.plan_expires_at > ${now.toISOString()}::timestamptz
        and a.phone is not null and a.phone <> ''
        and ((a.plan_expires_at at time zone 'Asia/Kolkata')::date - ${today}::date)
            in (${sql.join(REMINDER_DAYS_BEFORE.map((d) => sql`${d}`), sql`, `)})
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
  if (!config.renewalRemindersAuto || timer || startup) return;
  const run = async () => {
    const db = getDb();
    const hour = Number(
      new Date().toLocaleString('en-GB', {
        hour: '2-digit',
        hour12: false,
        timeZone: 'Asia/Kolkata',
      }),
    );
    if (!db || running || hour < SEND_FROM_HOUR_IST) return;
    running = true;
    try {
      await sendDueRenewalReminders(
        db as unknown as Database,
        getSharedNotificationService(config),
        app.log,
      );
    } catch (error) {
      app.log.error(error, 'Automatic renewal reminder job failed');
    } finally {
      running = false;
    }
  };
  startup = setTimeout(() => void run(), 60_000);
  timer = setInterval(() => void run(), CHECK_EVERY_MS);
  app.log.info('Automatic renewal reminder scheduler started');
}

export function stopRenewalReminderScheduler(): void {
  if (startup) clearTimeout(startup);
  if (timer) clearInterval(timer);
  startup = null;
  timer = null;
}
