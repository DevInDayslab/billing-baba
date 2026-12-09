import { sql } from 'drizzle-orm';
import {
  boolean,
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
 * Admin-panel identities are deliberately separate from customer `accounts`
 * and `users`: own table, own password hash, own JWT secret.
 */
export const adminRoles = pgTable(
  'admin_roles',
  {
    id: uuidPrimaryKey(),
    /** Stable machine key, e.g. `super_admin`. */
    key: text('key').notNull(),
    name: text('name').notNull(),
    description: text('description'),
    /** Permission keys from `admin.permissions.ts`; `super_admin` ignores this. */
    permissions: text('permissions')
      .array()
      .notNull()
      .default(sql`'{}'::text[]`),
    /** System roles cannot be edited or removed from the UI. */
    isSystem: boolean('is_system').notNull().default(false),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [uniqueIndex('uq_admin_roles_key').on(table.key)],
);

export const adminUsers = pgTable(
  'admin_users',
  {
    id: uuidPrimaryKey(),
    /** Stored lower-cased. */
    email: text('email').notNull(),
    name: text('name').notNull(),
    passwordHash: text('password_hash').notNull(),
    roleId: uuid('role_id')
      .notNull()
      .references(() => adminRoles.id),
    isActive: boolean('is_active').notNull().default(true),
    /** Contact number and free-text note (e.g. who this login is assigned to). Searchable. */
    phone: text('phone'),
    note: text('note'),
    /** Forces a password change at next login (set for admin-created accounts). */
    mustChangePassword: boolean('must_change_password')
      .notNull()
      .default(false),
    failedLoginCount: integer('failed_login_count').notNull().default(0),
    lockedUntil: timestamptz('locked_until'),
    lastLoginAt: timestamptz('last_login_at'),
    /** Bumped on password change / deactivation; invalidates issued tokens. */
    tokenVersion: integer('token_version').notNull().default(0),
    createdBy: uuid('created_by'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_admin_users_email').on(table.email),
    index('idx_admin_users_role_id').on(table.roleId),
  ],
);

/** One row per sales/support contact attempt with a customer (renewal outreach). */
export const renewalContacts = pgTable(
  'renewal_contacts',
  {
    id: uuidPrimaryKey(),
    accountId: uuid('account_id').notNull(),
    adminUserId: uuid('admin_user_id'),
    /** Snapshot so history stays readable if the admin is later removed. */
    adminName: text('admin_name'),
    channel: text('channel').notNull(),
    outcome: text('outcome').notNull(),
    note: text('note'),
    /** Coupon the rep offered, if any (code only, no FK: codes may change). */
    couponCode: text('coupon_code'),
    followUpAt: timestamptz('follow_up_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_renewal_contacts_account').on(table.accountId, table.createdAt),
    index('idx_renewal_contacts_followup').on(table.followUpAt),
  ],
);

/** Append-only record of every admin action. */
export const adminAuditLogs = pgTable(
  'admin_audit_logs',
  {
    id: uuidPrimaryKey(),
    adminUserId: uuid('admin_user_id'),
    /** Snapshot so the log stays readable if the admin is later removed. */
    adminEmail: text('admin_email'),
    action: text('action').notNull(),
    resourceType: text('resource_type'),
    resourceId: text('resource_id'),
    summary: text('summary').notNull(),
    before: jsonb('before').$type<Record<string, unknown>>(),
    after: jsonb('after').$type<Record<string, unknown>>(),
    ip: text('ip'),
    userAgent: text('user_agent'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_admin_audit_logs_created_at').on(table.createdAt),
    index('idx_admin_audit_logs_admin').on(table.adminUserId, table.createdAt),
    index('idx_admin_audit_logs_resource').on(
      table.resourceType,
      table.resourceId,
    ),
  ],
);

/** One-time "forgot password" links. Only the SHA-256 of the token is kept. */
export const adminPasswordResets = pgTable(
  'admin_password_resets',
  {
    id: uuidPrimaryKey(),
    adminUserId: uuid('admin_user_id')
      .notNull()
      .references(() => adminUsers.id, { onDelete: 'cascade' }),
    tokenHash: text('token_hash').notNull(),
    expiresAt: timestamptz('expires_at').notNull(),
    usedAt: timestamptz('used_at'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_admin_password_resets_token').on(table.tokenHash),
    index('idx_admin_password_resets_user').on(
      table.adminUserId,
      table.createdAt,
    ),
  ],
);
