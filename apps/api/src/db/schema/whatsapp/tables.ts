import {
  index,
  integer,
  jsonb,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { timestamptz, uuidPrimaryKey } from '../columns';

/**
 * Server-only WhatsApp assistant tables (never synced to devices).
 * Message bodies can contain business data: do not log them.
 */

/** Every inbound/outbound WhatsApp message. `provider_message_id` makes webhook retries idempotent. */
export const waMessages = pgTable(
  'wa_messages',
  {
    id: uuidPrimaryKey(),
    /** Twilio MessageSid (SM…/MM…). Unique: a retried webhook is a no-op. */
    providerMessageId: text('provider_message_id').notNull(),
    direction: text('direction').notNull(), // 'inbound' | 'outbound'
    phoneE164: text('phone_e164').notNull(),
    body: text('body'),
    numMedia: integer('num_media').notNull().default(0),
    /** [{ url, content_type }] as received; downloaded separately. */
    mediaJson: jsonb('media_json'),
    /** received | queued | sent | delivered | read | failed | undelivered */
    status: text('status').notNull().default('received'),
    errorCode: text('error_code'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_wa_messages_provider_message_id').on(
      table.providerMessageId,
    ),
    index('idx_wa_messages_phone_created').on(table.phoneE164, table.createdAt),
  ],
);

/**
 * Postgres-backed work queue. Jobs for the same phone number run strictly in
 * order and never concurrently (see WhatsAppRepository.claimNextJob).
 */
export const waJobs = pgTable(
  'wa_jobs',
  {
    id: uuidPrimaryKey(),
    kind: text('kind').notNull().default('inbound_message'),
    messageId: uuid('message_id')
      .notNull()
      .references(() => waMessages.id, { onDelete: 'cascade' }),
    phoneE164: text('phone_e164').notNull(),
    /** pending | processing | done | failed */
    status: text('status').notNull().default('pending'),
    attempts: integer('attempts').notNull().default(0),
    runAt: timestamptz('run_at').notNull().defaultNow(),
    lockedAt: timestamptz('locked_at'),
    lastError: text('last_error'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_wa_jobs_claim').on(table.status, table.runAt),
    index('idx_wa_jobs_phone').on(table.phoneE164, table.status),
  ],
);
