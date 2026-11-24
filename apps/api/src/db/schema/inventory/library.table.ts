import {
  boolean,
  index,
  pgTable,
  text,
  uniqueIndex,
} from 'drizzle-orm/pg-core';
import { money, timestamptz, uuidPrimaryKey } from '../columns';

/**
 * Billing Baba master item library. Global (not business-scoped, not synced):
 * businesses browse it and copy rows into their own `items` table.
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
  ],
);
