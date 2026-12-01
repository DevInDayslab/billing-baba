import type { Database } from '../../db/client';
import { AdminRepository } from './admin.repository';

export type AuditListQuery = {
  adminUserId?: string;
  action?: string;
  resourceType?: string;
  q?: string;
  from?: Date;
  to?: Date;
  page: number;
  limit: number;
};

export async function listAuditLogs(db: Database, query: AuditListQuery) {
  const { rows, total } = await new AdminRepository(db).listAudit({
    ...query,
    limit: query.limit,
    offset: (query.page - 1) * query.limit,
  });
  return {
    total,
    rows: rows.map((row) => ({
      id: row.id,
      adminUserId: row.adminUserId,
      adminEmail: row.adminEmail,
      action: row.action,
      resourceType: row.resourceType,
      resourceId: row.resourceId,
      summary: row.summary,
      before: row.before,
      after: row.after,
      ip: row.ip,
      createdAt: row.createdAt.toISOString(),
    })),
  };
}
