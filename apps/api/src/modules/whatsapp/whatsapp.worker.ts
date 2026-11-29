import type { FastifyBaseLogger, FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { createNotificationProvider } from '../../providers/notification/create-notification-provider';
import { maskPhoneE164 } from '../../shared/utils/phone-number';
import {
  type StoredMessage,
  WhatsAppRepository,
  type WhatsAppStore,
} from './whatsapp.repository';

/**
 * What to do with one inbound message. The AI assistant plugs in here in the
 * next step; today only `log` and `echo` exist.
 */
export type InboundHandler = (
  message: StoredMessage,
  ctx: { log: FastifyBaseLogger },
) => Promise<void>;

/** Store-only: proves the pipe works end to end without replying. */
export const logHandler: InboundHandler = async (message, { log }) => {
  log.info(
    { phone: maskPhoneE164(message.phoneE164), media: message.numMedia },
    'whatsapp message processed (log mode)',
  );
};

/** Dev/test only: replies with the received text. Needs Twilio sending to be approved. */
export function createEchoHandler(
  config: AppConfig,
  store: WhatsAppStore,
): InboundHandler {
  const provider = createNotificationProvider(config);
  return async (message, { log }) => {
    const text = message.body?.trim() || '(no text)';
    const result = await provider.sendText({
      to: message.phoneE164,
      body: `Echo: ${text}`.slice(0, 1000),
    });
    if (!result.success) {
      // Throw so the job is retried with backoff and ends up `failed` if it persists.
      throw new Error(`send failed: ${result.error?.code ?? 'UNKNOWN'}`);
    }
    if (result.providerMessageId) {
      await store.recordOutbound({
        providerMessageId: result.providerMessageId,
        phoneE164: message.phoneE164,
        body: `Echo: ${text}`.slice(0, 1000),
      });
    }
    log.info({ phone: maskPhoneE164(message.phoneE164) }, 'whatsapp echo sent');
  };
}

const POLL_INTERVAL_MS = 1_000;
const MAX_ATTEMPTS = 3;
const STUCK_AFTER_MS = 5 * 60_000;

/** Processes at most one job; returns true if a job was handled (so the loop can continue immediately). */
export async function processNextJob(
  store: WhatsAppStore,
  handler: InboundHandler,
  log: FastifyBaseLogger,
): Promise<boolean> {
  const job = await store.claimNextJob();
  if (!job) return false;

  try {
    const message = await store.getMessage(job.messageId);
    if (!message) {
      await store.completeJob(job.jobId); // message deleted: nothing to do
      return true;
    }
    await handler(message, { log });
    await store.completeJob(job.jobId);
  } catch (error) {
    const reason = error instanceof Error ? error.message : 'unknown error';
    log.error(
      { jobId: job.jobId, attempts: job.attempts, reason },
      'whatsapp job failed',
    );
    await store.failJob(job.jobId, job.attempts, MAX_ATTEMPTS, reason);
  }
  return true;
}

let timer: NodeJS.Timeout | null = null;
let stuckTimer: NodeJS.Timeout | null = null;

export function startWhatsAppWorker(
  app: FastifyInstance,
  config: AppConfig,
  store?: WhatsAppStore,
): void {
  if (timer || config.whatsappAssistantMode === 'off') return;

  const db = getDb();
  const repo = store ?? (db ? new WhatsAppRepository(db) : null);
  if (!repo) {
    app.log.warn('WhatsApp worker not started: database is not configured');
    return;
  }

  const handler =
    config.whatsappAssistantMode === 'echo'
      ? createEchoHandler(config, repo)
      : logHandler;

  let running = false;
  const tick = async () => {
    if (running) return;
    running = true;
    try {
      // Drain everything runnable, then sleep until the next tick.
      while (await processNextJob(repo, handler, app.log)) {
        /* keep going */
      }
    } catch (error) {
      app.log.error(error, 'whatsapp worker tick failed');
    } finally {
      running = false;
    }
  };

  timer = setInterval(() => void tick(), POLL_INTERVAL_MS);
  stuckTimer = setInterval(() => {
    void repo
      .recoverStuckJobs(STUCK_AFTER_MS)
      .then(
        (n) =>
          n > 0 && app.log.warn({ count: n }, 'recovered stuck whatsapp jobs'),
      )
      .catch((error) =>
        app.log.error(error, 'whatsapp stuck-job recovery failed'),
      );
  }, 60_000);

  app.log.info(
    `WhatsApp worker started (mode: ${config.whatsappAssistantMode})`,
  );
}

export function stopWhatsAppWorker(): void {
  if (timer) clearInterval(timer);
  if (stuckTimer) clearInterval(stuckTimer);
  timer = null;
  stuckTimer = null;
}
