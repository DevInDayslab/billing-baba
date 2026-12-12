import type { FastifyPluginAsync } from 'fastify';
import { z } from 'zod';
import { getDb } from '../../db/client';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { AppError } from '../../shared/errors/app-error';
import { BusinessMembershipRepository } from '../../shared/repositories/business-membership.repository';
import { handleDataReport } from '../reports/reports.controller-helpers';
import { buildSheets, EXCEL_SHEET_TYPES } from './build-sheets';
import { ExcelExportRepository } from './excel-export.repository';

const day = z.string().date();

const querySchema = z.object({
  /** Comma-separated sheet types; all of them when left out. */
  types: z
    .string()
    .transform((value) => value.split(','))
    .pipe(z.array(z.enum(EXCEL_SHEET_TYPES)))
    .optional(),
  from: day.optional(),
  to: day.optional(),
});

export const excelExportModule: FastifyPluginAsync = async (app) => {
  app.get(
    '/',
    { preHandler: [authenticate, requireBusiness] },
    (request, reply) =>
      handleDataReport(
        request,
        reply,
        querySchema,
        async (businessId, accountId, query: z.infer<typeof querySchema>) => {
          const db = getDb();
          if (!db) {
            throw new AppError(
              'DATABASE_NOT_CONFIGURED',
              'Database is not configured',
              503,
            );
          }
          const member = await new BusinessMembershipRepository(
            db,
          ).hasBusinessMembership(businessId, accountId);
          if (!member) {
            throw new AppError(
              'FORBIDDEN',
              'You do not have access to this business',
              403,
            );
          }
          const data = await new ExcelExportRepository(db).getData(businessId);
          return {
            sheets: buildSheets(data, query.types ?? EXCEL_SHEET_TYPES, {
              from: query.from ?? null,
              to: query.to ?? null,
            }),
          };
        },
      ),
  );
};
