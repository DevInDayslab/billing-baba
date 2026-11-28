import { and, asc, eq, ilike, sql } from 'drizzle-orm';
import type { FastifyPluginAsync } from 'fastify';
import { z } from 'zod';
import { getDb } from '../../db/client';
import { libraryItems } from '../../db/schema/inventory/library.table';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';

const itemsQuerySchema = z.object({
  industry: z.string().trim().min(1).optional(),
  category: z.string().trim().min(1).optional(),
  brand: z.string().trim().min(1).optional(),
  search: z.string().trim().min(1).max(100).optional(),
  limit: z.coerce.number().int().min(1).max(500).default(200),
  offset: z.coerce.number().int().min(0).default(0),
});

const categoriesQuerySchema = z.object({
  industry: z.string().trim().min(1).optional(),
});

const brandsQuerySchema = z.object({
  industry: z.string().trim().min(1).optional(),
  category: z.string().trim().min(1).optional(),
});

function requireDb() {
  const db = getDb();
  if (!db) {
    throw new AppError('INTERNAL_ERROR', 'Database unavailable', 503);
  }
  return db;
}

function parse<T>(schema: z.ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) {
    throw new AppError('VALIDATION_ERROR', 'Invalid query parameters', 400);
  }
  return result.data;
}

/** Escape LIKE wildcards in user input. */
const likeEscape = (value: string) => value.replace(/[\\%_]/g, '\\$&');

export const createLibraryRoutes = (): FastifyPluginAsync => {
  return async (app) => {
    const preHandler = [authenticate, requireBusiness];

    app.get('/industries', { preHandler }, async (_request, reply) => {
      const db = requireDb();
      const rows = await db
        .select({
          industry: libraryItems.industry,
          itemCount: sql<number>`count(*)::int`,
        })
        .from(libraryItems)
        .where(eq(libraryItems.isActive, true))
        .groupBy(libraryItems.industry)
        .orderBy(asc(libraryItems.industry));
      return sendData(reply, rows);
    });

    app.get('/categories', { preHandler }, async (request, reply) => {
      const db = requireDb();
      const query = parse(categoriesQuerySchema, request.query);
      const filters = [eq(libraryItems.isActive, true)];
      if (query.industry)
        filters.push(eq(libraryItems.industry, query.industry));
      const rows = await db
        .select({
          category: libraryItems.category,
          itemCount: sql<number>`count(*)::int`,
        })
        .from(libraryItems)
        .where(and(...filters))
        .groupBy(libraryItems.category)
        .orderBy(asc(libraryItems.category));
      return sendData(reply, rows);
    });

    app.get('/brands', { preHandler }, async (request, reply) => {
      const db = requireDb();
      const query = parse(brandsQuerySchema, request.query);
      const filters = [
        eq(libraryItems.isActive, true),
        sql`${libraryItems.brand} IS NOT NULL`,
      ];
      if (query.industry)
        filters.push(eq(libraryItems.industry, query.industry));
      if (query.category)
        filters.push(eq(libraryItems.category, query.category));
      const rows = await db
        .selectDistinct({ brand: libraryItems.brand })
        .from(libraryItems)
        .where(and(...filters))
        .orderBy(asc(libraryItems.brand));
      return sendData(
        reply,
        rows.map((row) => row.brand).filter((b): b is string => !!b),
      );
    });

    app.get('/items', { preHandler }, async (request, reply) => {
      const db = requireDb();
      const query = parse(itemsQuerySchema, request.query);
      const filters = [eq(libraryItems.isActive, true)];
      if (query.industry)
        filters.push(eq(libraryItems.industry, query.industry));
      if (query.category)
        filters.push(eq(libraryItems.category, query.category));
      if (query.brand) filters.push(eq(libraryItems.brand, query.brand));
      if (query.search) {
        filters.push(ilike(libraryItems.name, `%${likeEscape(query.search)}%`));
      }
      const rows = await db
        .select({
          id: libraryItems.id,
          industry: libraryItems.industry,
          category: libraryItems.category,
          brand: libraryItems.brand,
          name: libraryItems.name,
          mrp: libraryItems.mrp,
          salePrice: libraryItems.salePrice,
          hsnCode: libraryItems.hsnCode,
          taxRate: libraryItems.taxRate,
          baseUnit: libraryItems.baseUnit,
        })
        .from(libraryItems)
        .where(and(...filters))
        .orderBy(asc(libraryItems.name))
        .limit(query.limit)
        .offset(query.offset);
      return sendData(reply, rows);
    });
  };
};
