import { sql } from 'drizzle-orm';
import {
  bigint,
  boolean,
  date,
  index,
  integer,
  jsonb,
  pgTable,
  primaryKey,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { timestamptz, uuidPrimaryKey } from '../columns';
import { accounts } from '../identity/tables';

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

/**
 * A WhatsApp number linked to a Billing Baba account. Created automatically on
 * first contact when the sender's number equals the account's login phone (the
 * same trust the app's OTP login uses). A revoked row means the owner opted out.
 */
export const waIdentities = pgTable(
  'wa_identities',
  {
    id: uuidPrimaryKey(),
    phoneE164: text('phone_e164').notNull(),
    accountId: uuid('account_id')
      .notNull()
      .references(() => accounts.id),
    /** active | revoked */
    status: text('status').notNull().default('active'),
    /** Business the assistant currently acts on (owners with several businesses can switch). */
    activeBusinessId: uuid('active_business_id'),
    linkedAt: timestamptz('linked_at').notNull().defaultNow(),
    revokedAt: timestamptz('revoked_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_wa_identities_active_phone')
      .on(table.phoneE164)
      .where(sql`${table.status} = 'active'`),
    index('idx_wa_identities_account').on(table.accountId),
  ],
);

/** WhatsApp onboarding / plan-purchase conversation state, one row per phone number. */
export const waOnboarding = pgTable('wa_onboarding', {
  phoneE164: text('phone_e164').primaryKey(),
  state: text('state').notNull(),
  data: jsonb('data').notNull().default({}),
  createdAt: timestamptz('created_at').notNull().defaultNow(),
  updatedAt: timestamptz('updated_at').notNull().defaultNow(),
});

/**
 * One-time codes an owner creates in the app to link ANOTHER WhatsApp number
 * (for example the shopkeeper's main WhatsApp, different from the number they
 * registered with). Only a hash is stored.
 */
export const waLinkCodes = pgTable(
  'wa_link_codes',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id')
      .notNull()
      .references(() => accounts.id),
    codeHash: text('code_hash').notNull(),
    expiresAt: timestamptz('expires_at').notNull(),
    usedAt: timestamptz('used_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_wa_link_codes_account').on(table.accountId),
    index('idx_wa_link_codes_hash').on(table.codeHash),
  ],
);

/**
 * A financial action the assistant has PREPARED and shown to the owner. Nothing
 * is written to the books until the owner confirms (a button tap or a typed yes).
 * One live action per phone number; it expires after 10 minutes.
 */
export const aiPendingActions = pgTable(
  'ai_pending_actions',
  {
    id: uuidPrimaryKey(),
    phoneE164: text('phone_e164').notNull(),
    accountId: uuid('account_id').notNull(),
    businessId: uuid('business_id').notNull(),
    /** create_party | create_sale_invoice | create_quotation | convert_quotation */
    kind: text('kind').notNull(),
    payload: jsonb('payload').notNull(),
    previewText: text('preview_text').notNull(),
    /** pending | executing | done | cancelled | expired | failed */
    status: text('status').notNull().default('pending'),
    result: jsonb('result'),
    error: text('error'),
    expiresAt: timestamptz('expires_at').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_ai_pending_phone_status').on(table.phoneE164, table.status),
  ],
);

/** Every tool the assistant ran for an owner (no message text, no arguments). */
export const aiAuditLog = pgTable(
  'ai_audit_log',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').notNull(),
    businessId: uuid('business_id').notNull(),
    tool: text('tool').notNull(),
    ok: boolean('ok').notNull(),
    errorCode: text('error_code'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_ai_audit_account_created').on(table.accountId, table.createdAt),
  ],
);

/** Model usage per account per day (UTC date), for cost tracking and a safety cap. */
export const aiUsage = pgTable(
  'ai_usage',
  {
    accountId: uuid('account_id').notNull(),
    day: date('day').notNull(),
    turns: integer('turns').notNull().default(0),
    llmCalls: integer('llm_calls').notNull().default(0),
    inputTokens: integer('input_tokens').notNull().default(0),
    outputTokens: integer('output_tokens').notNull().default(0),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    primaryKey({
      columns: [table.accountId, table.day],
      name: 'ai_usage_pkey',
    }),
  ],
);

/**
 * Billing Baba Drive: files the owner sends on WhatsApp. Bytes live in S3 (see media_assets);
 * the quota is the sum of file_size of live rows per account.
 */
export const driveFiles = pgTable(
  'drive_files',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').notNull(),
    businessId: uuid('business_id').notNull(),
    assetId: uuid('asset_id'),
    storageKey: text('storage_key').notNull(),
    title: text('title').notNull(),
    category: text('category').notNull().default('other'),
    summary: text('summary').notNull().default(''),
    keywords: text('keywords').notNull().default(''),
    extractedText: text('extracted_text').notNull().default(''),
    originalName: text('original_name'),
    mimeType: text('mime_type').notNull(),
    fileSize: bigint('file_size', { mode: 'number' }).notNull(),
    /** uploading (space reserved) | ready */
    status: text('status').notNull().default('uploading'),
    docDate: date('doc_date'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    deletedAt: timestamptz('deleted_at'),
    /** drive_folders.id; null = My Drive. */
    folderId: uuid('folder_id'),
    starred: boolean('starred').notNull().default(false),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    /** In Trash since; deletedAt is permanent removal. */
    trashedAt: timestamptz('trashed_at'),
    trashRootId: uuid('trash_root_id'),
  },
  (table) => [
    index('idx_drive_files_account_live')
      .on(table.accountId)
      .where(sql`${table.deletedAt} is null`),
    index('idx_drive_files_business_created')
      .on(table.businessId, table.createdAt.desc())
      .where(sql`${table.deletedAt} is null`),
  ],
);

/** Folders of Billing Baba Drive. No foreign keys: account purge matches business_id. */
export const driveFolders = pgTable(
  'drive_folders',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').notNull(),
    businessId: uuid('business_id').notNull(),
    parentId: uuid('parent_id'),
    name: text('name').notNull(),
    color: text('color'),
    starred: boolean('starred').notNull().default(false),
    /** `whatsapp` = where WhatsApp files arrive. */
    systemKey: text('system_key'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
    trashedAt: timestamptz('trashed_at'),
    trashRootId: uuid('trash_root_id'),
  },
  (table) => [
    index('idx_drive_folders_business').on(table.businessId, table.accountId),
    uniqueIndex('uq_drive_folders_system')
      .on(table.businessId, table.systemKey)
      .where(
        sql`${table.systemKey} is not null and ${table.trashedAt} is null`,
      ),
  ],
);

/** Short-lived links standing for a long signed storage URL (see whatsapp/short-links). */
export const fileLinks = pgTable(
  'file_links',
  {
    id: text('id').primaryKey(),
    url: text('url').notNull(),
    expiresAt: timestamptz('expires_at').notNull(),
  },
  (table) => [index('idx_file_links_expires').on(table.expiresAt)],
);

/**
 * Members of a business (besides its owner) who may use the owner's Drive.
 * A row means "allowed"; revoking deletes it.
 */
export const driveAccessGrants = pgTable(
  'drive_access_grants',
  {
    id: uuidPrimaryKey(),
    businessId: uuid('business_id').notNull(),
    accountId: uuid('account_id')
      .notNull()
      .references(() => accounts.id),
    grantedBy: uuid('granted_by')
      .notNull()
      .references(() => accounts.id),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_drive_access_grants_business_account').on(
      table.businessId,
      table.accountId,
    ),
  ],
);
