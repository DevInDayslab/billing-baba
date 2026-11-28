import {
  index,
  integer,
  jsonb,
  pgTable,
  primaryKey,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { businesses } from '../business/tables';
import { timestamptz, uuidPrimaryKey } from '../columns';
import {
  integrationAuditActorEnum,
  integrationCredentialRoleEnum,
  integrationCredentialStatusEnum,
  integrationProviderEnum,
  integrationStatusEnum,
} from '../enums';

export const businessIntegrations = pgTable(
  'business_integrations',
  {
    integrationId: uuid('integration_id').primaryKey().defaultRandom(),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id),
    provider: integrationProviderEnum('provider').notNull(),
    status: integrationStatusEnum('status').notNull().default('pending'),
    nazdikwalaVendorId: uuid('nazdikwala_vendor_id'),
    settings: jsonb('settings').notNull().default({}),
    lastEventAt: timestamptz('last_event_at'),
    lastError: text('last_error'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_business_integrations_business_provider').on(
      table.businessId,
      table.provider,
    ),
    index('idx_business_integrations_business_id').on(table.businessId),
    index('idx_business_integrations_vendor_id').on(table.nazdikwalaVendorId),
  ],
);

export const integrationLinkChallenges = pgTable(
  'integration_link_challenges',
  {
    linkChallengeId: uuid('link_challenge_id').primaryKey().defaultRandom(),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id),
    integrationId: uuid('integration_id')
      .notNull()
      .references(() => businessIntegrations.integrationId),
    codeHash: text('code_hash').notNull(),
    codeLookupHash: text('code_lookup_hash'),
    expiresAt: timestamptz('expires_at').notNull(),
    consumedAt: timestamptz('consumed_at'),
    invalidatedAt: timestamptz('invalidated_at'),
    verificationAttemptCount: integer('verification_attempt_count')
      .notNull()
      .default(0),
    maxAttempts: integer('max_attempts').notNull().default(5),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_integration_link_challenges_business').on(table.businessId),
    index('idx_integration_link_challenges_integration').on(
      table.integrationId,
    ),
    index('idx_integration_link_challenges_code_lookup').on(
      table.codeLookupHash,
    ),
  ],
);

export const integrationAuthorizationCodes = pgTable(
  'integration_authorization_codes',
  {
    id: uuidPrimaryKey(),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id),
    integrationId: uuid('integration_id')
      .notNull()
      .references(() => businessIntegrations.integrationId),
    nazdikwalaVendorId: uuid('nazdikwala_vendor_id').notNull(),
    linkChallengeId: uuid('link_challenge_id')
      .notNull()
      .references(() => integrationLinkChallenges.linkChallengeId),
    codeHash: text('code_hash').notNull(),
    expiresAt: timestamptz('expires_at').notNull(),
    consumedAt: timestamptz('consumed_at'),
    invalidationReason: text('invalidation_reason'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_integration_auth_codes_integration').on(table.integrationId),
    index('idx_integration_auth_codes_pending').on(
      table.integrationId,
      table.consumedAt,
    ),
  ],
);

export const integrationPartnerCredentials = pgTable(
  'integration_partner_credentials',
  {
    id: uuidPrimaryKey(),
    integrationId: uuid('integration_id')
      .notNull()
      .references(() => businessIntegrations.integrationId),
    secretCiphertext: text('secret_ciphertext').notNull(),
    keyVersion: integer('key_version').notNull().default(1),
    credentialRole: integrationCredentialRoleEnum('credential_role')
      .notNull()
      .default('verify_inbound'),
    status: integrationCredentialStatusEnum('status')
      .notNull()
      .default('active'),
    graceExpiresAt: timestamptz('grace_expires_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    revokedAt: timestamptz('revoked_at'),
  },
  (table) => [
    index('idx_integration_partner_creds_integration').on(table.integrationId),
    index('idx_integration_partner_creds_status').on(
      table.integrationId,
      table.status,
    ),
  ],
);

export const integrationInboundEvents = pgTable(
  'integration_inbound_events',
  {
    integrationId: uuid('integration_id')
      .notNull()
      .references(() => businessIntegrations.integrationId),
    eventId: uuid('event_id').notNull(),
    eventType: text('event_type').notNull(),
    processedAt: timestamptz('processed_at').notNull().defaultNow(),
  },
  (table) => [
    primaryKey({
      columns: [table.integrationId, table.eventId],
      name: 'integration_inbound_events_pkey',
    }),
    index('idx_integration_inbound_events_integration').on(table.integrationId),
  ],
);

export const integrationRequestNonces = pgTable(
  'integration_request_nonces',
  {
    integrationId: uuid('integration_id')
      .notNull()
      .references(() => businessIntegrations.integrationId),
    nonce: uuid('nonce').notNull(),
    seenAt: timestamptz('seen_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_integration_request_nonces').on(
      table.integrationId,
      table.nonce,
    ),
  ],
);

export const integrationIdempotencyKeys = pgTable(
  'integration_idempotency_keys',
  {
    id: uuidPrimaryKey(),
    scope: text('scope').notNull(),
    businessId: uuid('business_id').references(() => businesses.id),
    integrationId: uuid('integration_id').references(
      () => businessIntegrations.integrationId,
    ),
    idempotencyKey: text('idempotency_key').notNull(),
    requestHash: text('request_hash').notNull(),
    responseJson: jsonb('response_json').notNull(),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_integration_idempotency_scope_key').on(
      table.scope,
      table.idempotencyKey,
    ),
  ],
);

export const integrationPlatformSecrets = pgTable(
  'integration_platform_secrets',
  {
    id: uuidPrimaryKey(),
    counterpart: text('counterpart').notNull(),
    direction: text('direction').notNull(),
    secretCiphertext: text('secret_ciphertext').notNull(),
    keyVersion: integer('key_version').notNull().default(1),
    status: integrationCredentialStatusEnum('status')
      .notNull()
      .default('active'),
    graceExpiresAt: timestamptz('grace_expires_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    revokedAt: timestamptz('revoked_at'),
  },
  (table) => [
    index('idx_integration_platform_secrets_lookup').on(
      table.counterpart,
      table.direction,
      table.status,
    ),
  ],
);

export const integrationAuditEvents = pgTable(
  'integration_audit_events',
  {
    id: uuidPrimaryKey(),
    integrationId: uuid('integration_id').references(
      () => businessIntegrations.integrationId,
    ),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id),
    eventType: text('event_type').notNull(),
    actor: integrationAuditActorEnum('actor').notNull(),
    accountId: uuid('account_id'),
    correlationId: text('correlation_id'),
    metadata: jsonb('metadata').notNull().default({}),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_integration_audit_integration').on(table.integrationId),
    index('idx_integration_audit_business').on(table.businessId),
  ],
);
