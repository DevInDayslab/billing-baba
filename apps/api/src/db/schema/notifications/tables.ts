import {
  boolean,
  date,
  integer,
  jsonb,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { businesses } from '../business/tables';
import { accounts } from '../identity/tables';
import { syncedBusinessColumns, timestamptz, uuidPrimaryKey } from '../columns';
import { parties } from '../crm/tables';
import { alertTypeEnum, todoPriorityEnum } from '../enums';

const businessId = () =>
  syncedBusinessColumns.businessId.notNull().references(() => businesses.id);

export const alerts = pgTable('alerts', {
  ...syncedBusinessColumns,
  businessId: businessId(),
  alertType: alertTypeEnum('alert_type').notNull(),
  title: text('title').notNull(),
  message: text('message').notNull(),
  referenceId: uuid('reference_id'),
  referenceType: text('reference_type'),
  isRead: boolean('is_read').notNull().default(false),
});

export const todos = pgTable('todos', {
  ...syncedBusinessColumns,
  businessId: businessId(),
  title: text('title').notNull(),
  description: text('description'),
  priority: todoPriorityEnum('priority').notNull().default('medium'),
  category: text('category'),
  partyId: uuid('party_id').references(() => parties.id),
  dueDate: date('due_date'),
  reminderAt: timestamptz('reminder_at'),
  isCompleted: boolean('is_completed').notNull().default(false),
  completedAt: timestamptz('completed_at'),
  isPinned: boolean('is_pinned').notNull().default(false),
  linkedInvoiceId: uuid('linked_invoice_id'),
  linkedPurchaseId: uuid('linked_purchase_id'),
  linkedProductId: uuid('linked_product_id'),
  attachmentIds: jsonb('attachment_ids')
    .$type<string[]>()
    .notNull()
    .default([]),
});

export const partyReminderSchedules = pgTable(
  'party_reminder_schedules',
  {
    id: uuidPrimaryKey(),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    partyId: uuid('party_id')
      .notNull()
      .references(() => parties.id, { onDelete: 'cascade' }),
    frequency: text('frequency').notNull(),
    customIntervalDays: integer('custom_interval_days'),
    nextReminderAt: timestamptz('next_reminder_at').notNull(),
    sendCopyToMyself: boolean('send_copy_to_myself').notNull().default(false),
    ownerCopyNotifiedAt: timestamptz('owner_copy_notified_at'),
    createdByAccountId: uuid('created_by_account_id').references(
      () => accounts.id,
    ),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_party_reminder_schedules_business_party').on(
      table.businessId,
      table.partyId,
    ),
  ],
);
