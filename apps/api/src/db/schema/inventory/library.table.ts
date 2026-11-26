import { sql } from 'drizzle-orm';
import {
  boolean,
  index,
  integer,
  pgTable,
  text,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';
import { money, timestamptz, uuidPrimaryKey } from '../columns';
import { items } from './tables';

/**
 * Billing Baba master item library. Global (not business-scoped, not synced):
 * businesses browse it and copy rows into their own `items` table.
 * Rows come from seed migrations and from the vendor item sync (`source`).
 */
export const libraryItems = pgTable(
  'library_items',
  {
    id: uuidPrimaryKey(),
    industry: text('industry').notNull(),
    category: text('category').notNull(),
    brand: text('brand'),
    name: text('name').notNull(),
    mrp: money('mrp'),
    salePrice: money('sale_price').notNull().default('0'),
    hsnCode: text('hsn_code'),
    taxRate: money('tax_rate'),
    baseUnit: text('base_unit').notNull().default('pcs'),
    isActive: boolean('is_active').notNull().default(true),
    barcode: text('barcode'),
    source: text('source', { enum: ['seed', 'vendor'] })
      .notNull()
      .default('seed'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    uniqueIndex('uq_library_items_industry_category_name').on(
      table.industry,
      table.category,
      table.name,
    ),
    index('idx_library_items_category').on(table.industry, table.category),
    index('idx_library_items_name_key').on(
      sql`library_name_key(${table.name})`,
    ),
    index('idx_library_items_barcode')
      .on(table.barcode)
      .where(sql`${table.barcode} IS NOT NULL`),
  ],
);

/** Progress of copying each vendor product into the master library. */
export const libraryItemSync = pgTable(
  'library_item_sync',
  {
    itemId: uuid('item_id')
      .primaryKey()
      .references(() => items.id, { onDelete: 'cascade' }),
    status: text('status', {
      enum: [
        'pending',
        'added',
        'duplicate',
        'skipped',
        'failed',
        'pre_existing',
      ],
    })
      .notNull()
      .default('pending'),
    libraryItemId: uuid('library_item_id').references(() => libraryItems.id, {
      onDelete: 'set null',
    }),
    attempts: integer('attempts').notNull().default(0),
    nextAttemptAt: timestamptz('next_attempt_at').notNull().defaultNow(),
    lastError: text('last_error'),
    createdAt: timestamptz('created_at').notNull().defaultNow(),
    updatedAt: timestamptz('updated_at').notNull().defaultNow(),
  },
  (table) => [
    index('idx_library_item_sync_pending')
      .on(table.nextAttemptAt)
      .where(sql`${table.status} = 'pending'`),
  ],
);
