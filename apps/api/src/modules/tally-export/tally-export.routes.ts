import type { FastifyPluginAsync } from 'fastify';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { handleDataReport } from '../reports/reports.controller-helpers';
import { tallyExportQuerySchema } from './tally-export.schema';
import { TallyExportService } from './tally-export.service';

export const tallyExportModule: FastifyPluginAsync = async (app) => {
  const service = new TallyExportService();

  app.get(
    '/',
    { preHandler: [authenticate, requireBusiness] },
    (request, reply) =>
      handleDataReport(
        request,
        reply,
        tallyExportQuerySchema,
        (businessId, accountId, query) =>
          service.export(businessId, accountId, {
            from: query.from ?? null,
            to: query.to ?? null,
          }),
      ),
  );
};
