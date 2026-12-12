import type { FastifyBaseLogger, FastifyInstance } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { resolveStorageProvider } from '../../providers/storage';
import { maskPhoneE164 } from '../../shared/utils/phone-number';
import { createBrandingPorts } from '../ai-assistant/actions/branding';
import { createCommercePorts } from '../ai-assistant/actions/commerce';
import { ConfirmationService } from '../ai-assistant/actions/confirmation';
import { createSharePorts } from '../ai-assistant/actions/sharing';
import { DbPendingActionStore } from '../ai-assistant/actions/store';
import { GeminiLlmClient } from '../ai-assistant/gemini-llm-client';
import { kbSearchTool } from '../ai-assistant/knowledge';
import { ToolRegistry } from '../ai-assistant/tool-registry';
import { createDriveTools } from '../ai-assistant/tools/drive-tools';
import { createReadTools } from '../ai-assistant/tools/read-tools';
import { createTemplateTools } from '../ai-assistant/tools/template-tools';
import { createWriteTools } from '../ai-assistant/tools/write-tools';
import { DbAuditStore, DbUsageStore } from '../ai-assistant/usage';
import { DashboardService } from '../dashboard/dashboard.service';
import { DbDriveStore } from '../drive/drive.repository';
import { DriveService } from '../drive/drive.service';
import { DriveLibraryService } from '../drive/drive-library.service';
import { signUploadToken } from '../drive/drive-upload-token';
import { AttachmentHold } from '../media/attachment-hold';
import { createMediaIntake } from '../media/intake';
import { ReportsService } from '../reports/reports.service';
import { createAssistantHandler } from './assistant.handler';
import { createDocumentSender } from './document-sender';
import { createDriveFileSender } from './drive-sender';
import { AccessService } from './identity';
import { IdentityRepository } from './identity.repository';
import { LinkService } from './link';
import { createOnboardingPorts } from './onboarding/adapters';
import { OnboardingService } from './onboarding/service';
import { createReplySender, type ReplySender } from './reply-sender';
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

/** Dev/test only: replies with the received text. */
export function createEchoHandler(send: ReplySender): InboundHandler {
  return async (message, { log }) => {
    await send(
      message.phoneE164,
      `Echo: ${message.body?.trim() || '(no text)'}`,
    );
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

function buildHandler(
  app: FastifyInstance,
  config: AppConfig,
  repo: WhatsAppStore,
): InboundHandler | null {
  if (config.whatsappAssistantMode === 'log') return logHandler;
  const send = createReplySender(config, repo);
  if (config.whatsappAssistantMode === 'echo') return createEchoHandler(send);

  // assistant mode
  const db = getDb();
  const apiKey = process.env.GEMINI_API_KEY?.trim();
  if (!db || !apiKey) {
    app.log.error(
      'WhatsApp assistant mode needs a database and GEMINI_API_KEY; worker not started',
    );
    return null;
  }
  const identity = new IdentityRepository(db);
  const pendingStore = new DbPendingActionStore(db);
  const commerce = createCommercePorts(db);
  const sendDocument = createDocumentSender(config);
  const usage = new DbUsageStore(db);
  const audit = new DbAuditStore(db);
  const onboarding = new OnboardingService(
    createOnboardingPorts(db, config, app.log),
  );
  startOnboardingNotifier(app, onboarding, send);
  const llm = new GeminiLlmClient({
    apiKey,
    model: process.env.GEMINI_MODEL?.trim() || undefined,
  });
  // Drive and media need object storage; without it the assistant stays text-only.
  const provider = resolveStorageProvider(config);
  const driveLibrary = provider
    ? new DriveLibraryService(new DbDriveStore(db), provider)
    : undefined;
  const drive = provider
    ? new DriveService(new DbDriveStore(db), provider, {
        environment: config.environment,
        downloadTtlSeconds: 600,
        library: driveLibrary,
      })
    : null;
  const hold = new AttachmentHold();
  const branding = createBrandingPorts(db, provider, config.environment);
  const share = createSharePorts(config, commerce);
  const creds =
    config.twilioAccountSid && config.twilioAuthToken
      ? {
          accountSid: config.twilioAccountSid,
          authToken: config.twilioAuthToken,
        }
      : null;
  const sendDriveFile = createDriveFileSender(config);
  return createAssistantHandler({
    media: createMediaIntake({ creds, llm, hold, drive: drive ?? undefined }),
    onboarding,
    link: new LinkService(identity, identity),
    confirmation: new ConfirmationService(
      pendingStore,
      commerce,
      undefined,
      driveLibrary,
      branding,
      share,
    ),
    usage,
    sendDocument,
    access: new AccessService(identity),
    identity,
    store: repo,
    send,
    llm,
    buildRegistry: () =>
      new ToolRegistry(
        [
          kbSearchTool,
          ...createReadTools({
            dashboard: new DashboardService(),
            reports: new ReportsService(),
          } as never),
          ...createWriteTools({
            ports: commerce,
            store: pendingStore,
            sendDocument,
          }),
          ...createTemplateTools({
            branding,
            share,
            hold,
            store: pendingStore,
          }),
          ...(drive
            ? createDriveTools({
                drive,
                hold,
                store: pendingStore,
                sendFile: sendDriveFile,
                uploadLink:
                  config.jwtSecret && config.publicApiUrl
                    ? (scope) =>
                        `${config.publicApiUrl?.replace(/\/$/, '')}${config.apiPrefix}/drive/upload/${signUploadToken(scope, config.jwtSecret as string)}`
                    : undefined,
              })
            : []),
        ],
        {
          isLicensed: (accountId) => identity.isLicensed(accountId),
          maxCallsPerMinute: 60,
        },
        // Audit trail of every tool run (tool name and outcome only, never message text).
        (event) => void audit.record(event).catch(() => {}),
      ),
  });
}

let paidTimer: NodeJS.Timeout | null = null;

/**
 * Finishes onboarding when a payment lands: checks people who were sent a
 * payment link, and once their licence is active creates the business and
 * tells them on WhatsApp (they messaged within the last day, so a normal text
 * is allowed).
 */
function startOnboardingNotifier(
  app: FastifyInstance,
  onboarding: OnboardingService,
  send: ReplySender,
): void {
  if (paidTimer) return;
  let running = false;
  paidTimer = setInterval(() => {
    if (running) return;
    running = true;
    void (async () => {
      try {
        for (const session of await onboarding.awaitingPayment()) {
          const accountId = session.data.accountId;
          if (!accountId || !(await onboarding.isLicensed(accountId))) continue;
          const replies = await onboarding.completePaid(session);
          for (const body of replies) await send(session.phoneE164, body);
        }
      } catch (error) {
        app.log.error(error, 'whatsapp onboarding notifier failed');
      } finally {
        running = false;
      }
    })();
  }, 10_000);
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

  const handler = buildHandler(app, config, repo);
  if (!handler) return;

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
  if (paidTimer) clearInterval(paidTimer);
  paidTimer = null;
  timer = null;
  stuckTimer = null;
}
