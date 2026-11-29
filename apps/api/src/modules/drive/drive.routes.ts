import type { FastifyPluginAsync } from 'fastify';
import { z } from 'zod';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { resolveStorageProvider } from '../../providers/storage';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';
import { requireAuthContext } from '../inventory/inventory.controller-helpers';
import { DbDriveStore } from './drive.repository';
import { DriveService } from './drive.service';
import type { DriveFile } from './drive.types';

const listQuery = z.object({
  q: z.string().max(100).optional(),
  category: z.string().max(30).optional(),
  from: z
    .string()
    .regex(/^\d{4}-\d{2}-\d{2}$/)
    .optional(),
  to: z
    .string()
    .regex(/^\d{4}-\d{2}-\d{2}$/)
    .optional(),
  limit: z.coerce.number().int().min(1).max(100).default(30),
  offset: z.coerce.number().int().min(0).default(0),
});

const idParam = z.object({ id: z.string().uuid() });

const toJson = (f: DriveFile) => ({
  id: f.id,
  title: f.title,
  category: f.category,
  summary: f.summary,
  mime_type: f.mimeType,
  file_size: f.fileSize,
  doc_date: f.docDate,
  created_at: f.createdAt.toISOString(),
});

/** Read and manage Billing Baba Drive files (the Flutter screen follows later). Files arrive through WhatsApp. */
export function createDriveRoutes(config: AppConfig): FastifyPluginAsync {
  return async (app) => {
    const db = getDb();
    const provider = resolveStorageProvider(config);
    if (!db || !provider) return;
    const service = new DriveService(new DbDriveStore(db), provider, {
      environment: config.environment,
      downloadTtlSeconds: config.storageDownloadUrlTtlSeconds,
    });
    const preHandler = [authenticate, requireBusiness];
    const notFound = () => new AppError('NOT_FOUND', 'File not found', 404);

    app.get('/files', { preHandler }, async (request, reply) => {
      const scope = requireAuthContext(request);
      const q = listQuery.parse(request.query);
      const files = await service.search(scope, {
        terms: (q.q ?? '').split(/\s+/).filter((t) => t.length >= 2),
        category: q.category,
        from: q.from,
        to: q.to,
        limit: q.limit,
        offset: q.offset,
      });
      return sendData(reply, files.map(toJson));
    });

    app.get('/usage', { preHandler }, async (request, reply) => {
      const { accountId } = requireAuthContext(request);
      const u = await service.usage(accountId);
      return sendData(reply, {
        used_bytes: u.usedBytes,
        quota_bytes: u.quotaBytes,
        free_bytes: u.freeBytes,
        file_count: u.files,
        percent: u.percent,
        near_limit: u.nearLimit,
      });
    });

    app.get('/files/:id/url', { preHandler }, async (request, reply) => {
      const scope = requireAuthContext(request);
      const { id } = idParam.parse(request.params);
      const link = await service.downloadLink(scope, id);
      if (!link) throw notFound();
      return sendData(reply, {
        url: link.url,
        expires_at: link.expiresAt.toISOString(),
        file: toJson(link.file),
      });
    });

    app.delete('/files/:id', { preHandler }, async (request, reply) => {
      const scope = requireAuthContext(request);
      const { id } = idParam.parse(request.params);
      const removed = await service.remove(scope, id);
      if (!removed) throw notFound();
      return sendData(reply, { deleted: true, freed_bytes: removed.fileSize });
    });
  };
}
