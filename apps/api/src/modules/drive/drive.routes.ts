import { Readable } from 'node:stream';
import type {
  FastifyPluginAsync,
  FastifyRequest,
  preHandlerHookHandler,
} from 'fastify';
import { z } from 'zod';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { authenticate } from '../../middleware/auth.middleware';
import { requireBusiness } from '../../middleware/require-business.middleware';
import { resolveStorageProvider } from '../../providers/storage';
import { AccountEntitlementService } from '../../shared/entitlements/account-entitlement.service';
import { AppError } from '../../shared/errors/app-error';
import { sendData } from '../../shared/http/response';
import { GeminiLlmClient } from '../ai-assistant/gemini-llm-client';
import { requireAuthContext } from '../inventory/inventory.controller-helpers';
import { analyzeDocument, GEMINI_IMAGE_MIME } from '../media/analyzer';
import { createReplySender } from '../whatsapp/reply-sender';
import { resolveShortLink, storageKeyOf } from '../whatsapp/short-links';
import { WhatsAppRepository } from '../whatsapp/whatsapp.repository';
import { DbDriveStore } from './drive.repository';
import { DriveService } from './drive.service';
import type { DriveFile, DriveUsage } from './drive.types';
import { formatBytes } from './drive.types';
import {
  DbDriveAccessStore,
  DriveAccessService,
  type DriveMode,
} from './drive-access';
import { UPLOAD_PAGE } from './drive-upload-page';
import { verifyUploadToken } from './drive-upload-token';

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

/**
 * Drive endpoints for the logged-in app. Drive belongs to the business owner;
 * members the owner allowed use the same Drive. Writing needs an active plan;
 * reading also works for DRIVE_READ_ONLY_GRACE_DAYS after the plan expires.
 */
export function createDriveAppRoutes(deps: {
  drive: DriveService;
  access: DriveAccessService;
  preHandler: preHandlerHookHandler[];
}): FastifyPluginAsync {
  return async (app) => {
    const { drive, access, preHandler } = deps;
    const notFound = () => new AppError('NOT_FOUND', 'File not found', 404);
    const who = (request: FastifyRequest) => {
      const { accountId, businessId } = requireAuthContext(request);
      return { accountId, businessId };
    };
    const scopeOf = async (request: FastifyRequest, mode: DriveMode) =>
      (await access.resolve(who(request), mode)).scope;

    app.get('/me', { preHandler }, async (request, reply) => {
      const s = await access.status(who(request));
      return sendData(reply, {
        licensed: s.licensed,
        has_access: s.hasAccess,
        is_owner: s.isOwner,
        read_only: s.readOnly,
        read_only_until: s.readOnlyUntil?.toISOString() ?? null,
      });
    });

    app.get('/files', { preHandler }, async (request, reply) => {
      const scope = await scopeOf(request, 'read');
      const q = listQuery.parse(request.query);
      const files = await drive.search(scope, {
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
      const scope = await scopeOf(request, 'read');
      return sendData(reply, usageJson(await drive.usage(scope.accountId)));
    });

    app.get('/files/:id/url', { preHandler }, async (request, reply) => {
      const scope = await scopeOf(request, 'read');
      const { id } = idParam.parse(request.params);
      const link = await drive.downloadLink(scope, id);
      if (!link) throw notFound();
      return sendData(reply, {
        url: link.url,
        expires_at: link.expiresAt.toISOString(),
        file: toJson(link.file),
      });
    });

    app.delete('/files/:id', { preHandler }, async (request, reply) => {
      const scope = await scopeOf(request, 'write');
      const { id } = idParam.parse(request.params);
      const removed = await drive.remove(scope, id);
      if (!removed) throw notFound();
      return sendData(reply, { deleted: true, freed_bytes: removed.fileSize });
    });

    app.get('/access', { preHandler }, async (request, reply) => {
      const members = await access.listMembers(who(request));
      return sendData(
        reply,
        members.map((m) => ({
          account_id: m.accountId,
          name: m.name,
          phone: m.phone,
          role: m.role,
          has_access: m.hasAccess,
        })),
      );
    });

    app.put('/access/:accountId', { preHandler }, async (request, reply) => {
      const { accountId } = z
        .object({ accountId: z.string().uuid() })
        .parse(request.params);
      const { enabled } = z
        .object({ enabled: z.boolean() })
        .parse(request.body ?? {});
      await access.setAccess(who(request), accountId, enabled);
      return sendData(reply, { account_id: accountId, has_access: enabled });
    });

    // Upload from the app: the raw file is the body (any type, streamed).
    await app.register(async (up) => {
      up.removeAllContentTypeParsers();
      up.addContentTypeParser('*', (_req, payload, done) =>
        done(null, payload),
      );
      up.put(
        '/files',
        { preHandler, bodyLimit: 4 * 1024 ** 3 },
        async (request, reply) => {
          const scope = await scopeOf(request, 'write');
          const q = z
            .object({
              name: z.string().min(1).max(200),
              type: z.string().max(100).default('application/octet-stream'),
            })
            .parse(request.query);
          const size = Number(request.headers['content-length']);
          if (!Number.isFinite(size) || size <= 0)
            throw new AppError('EMPTY_FILE', 'The file is empty.', 411);
          const result = await drive.saveStream(scope, {
            body: request.body as AsyncIterable<Uint8Array>,
            declaredSize: size,
            mimeType:
              q.type.split(';')[0]?.trim().toLowerCase() ||
              'application/octet-stream',
            originalName: q.name,
          });
          if (!result.ok) {
            if (result.reason === 'quota' && result.usage)
              throw new AppError(
                'DRIVE_FULL',
                `Your Drive is full: this file is ${formatBytes(size)} but only ${formatBytes(result.usage.freeBytes)} is free (limit ${formatBytes(result.usage.quotaBytes)}).`,
                413,
              );
            throw new AppError(
              result.reason === 'blocked_type'
                ? 'BLOCKED_TYPE'
                : 'UPLOAD_FAILED',
              result.reason === 'blocked_type'
                ? 'Programs and installers cannot be stored.'
                : 'The upload failed. Please try again.',
              400,
            );
          }
          return sendData(reply, {
            file: toJson(result.file),
            usage: usageJson(result.usage),
            warning: result.warning ?? null,
          });
        },
      );
    });
  };
}

const escapeHtml = (text: string) =>
  text.replace(
    /[&<>"']/g,
    (c) =>
      ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[
        c
      ] as string,
  );

const usageJson = (u: DriveUsage) => ({
  used_bytes: u.usedBytes,
  quota_bytes: u.quotaBytes,
  free_bytes: u.freeBytes,
  file_count: u.files,
  percent: u.percent,
  near_limit: u.nearLimit,
});

/** Billing Baba Drive: app endpoints plus the WhatsApp upload link. Files also arrive through WhatsApp. */
export function createDriveRoutes(config: AppConfig): FastifyPluginAsync {
  return async (app) => {
    const db = getDb();
    const provider = resolveStorageProvider(config);
    if (!db || !provider) return;
    const apiKey = process.env.GEMINI_API_KEY?.trim();
    const llm = apiKey
      ? new GeminiLlmClient({
          apiKey,
          model: process.env.GEMINI_MODEL?.trim() || undefined,
        })
      : null;
    const service = new DriveService(new DbDriveStore(db), provider, {
      environment: config.environment,
      downloadTtlSeconds: config.storageDownloadUrlTtlSeconds,
      enrich: async (bytes, mimeType) => {
        if (!llm) return null;
        if (!GEMINI_IMAGE_MIME.has(mimeType) && mimeType !== 'application/pdf')
          return null;
        const { analysis: a } = await analyzeDocument(llm, bytes, mimeType);
        return {
          title: a.title,
          category: a.category,
          summary: a.summary,
          keywords: a.keywords,
          extractedText: a.text,
          docDate: a.docDate,
        };
      },
    });
    const notify = createReplySender(config, new WhatsAppRepository(db));
    const secret = config.jwtSecret;
    const access = new DriveAccessService(
      new DbDriveAccessStore(db),
      AccountEntitlementService.fromGlobalDb(),
    );
    await app.register(
      createDriveAppRoutes({
        drive: service,
        access,
        preHandler: [authenticate, requireBusiness],
      }),
    );

    // Upload link for files of any size (WhatsApp itself carries at most 16 MB).
    // Public, but only with a signed token that the owner got on WhatsApp.
    if (secret) {
      // Readable file names: streams a file we signed ourselves under a link that ends in its real name.
      app.get('/dl/:token/:name', async (request, reply) => {
        const { token, name } = z
          .object({ token: z.string().max(100), name: z.string().max(300) })
          .parse(request.params);
        const resolved = await resolveShortLink(token);
        if (!resolved) return reply.status(410).send({ error: 'Link expired' });
        const key = storageKeyOf(resolved);
        let target = resolved;
        if (key) {
          try {
            target = (
              await provider.createDownloadUrl({ key, expiresInSeconds: 300 })
            ).url;
          } catch {
            return reply.status(404).send({ error: 'File not found' });
          }
        }
        const upstream = await fetch(target, {
          signal: AbortSignal.timeout(300_000),
        });
        if (!upstream.ok || !upstream.body)
          return reply.status(404).send({ error: 'File not found' });
        const safe = name.replace(/["\\\r\n]/g, '');
        reply
          .header(
            'content-type',
            upstream.headers.get('content-type') ?? 'application/octet-stream',
          )
          .header(
            'content-disposition',
            `inline; filename="${safe.replace(/[^\x20-\x7e]/g, '_')}"; filename*=UTF-8''${encodeURIComponent(safe)}`,
          )
          .header('cache-control', 'private, no-store');
        const length = upstream.headers.get('content-length');
        if (length) reply.header('content-length', length);
        return reply.send(Readable.fromWeb(upstream.body as never));
      });

      await app.register(async (up) => {
        up.addContentTypeParser('*', (_req, payload, done) =>
          done(null, payload),
        );
        const claimsFor = (token: string) => verifyUploadToken(token, secret);
        // A link sent while the plan was active must not accept files after it ends.
        const planBlocks = async (ownerAccountId: string) => {
          try {
            await access.assertOwnerCanWrite(ownerAccountId);
            return null;
          } catch (error) {
            if (error instanceof AppError) return error.message;
            throw error;
          }
        };

        up.get('/upload/:token', async (request, reply) => {
          const { token } = z
            .object({ token: z.string().max(2000) })
            .parse(request.params);
          const claims = claimsFor(token);
          const blocked = claims ? await planBlocks(claims.accountId) : null;
          if (blocked) {
            return reply
              .status(403)
              .type('text/html; charset=utf-8')
              .send(
                `<!doctype html><meta name=viewport content="width=device-width"><body style="font-family:sans-serif;padding:24px"><h3>Uploads are paused</h3><p>${escapeHtml(blocked)}</p>`,
              );
          }
          if (!claims) {
            return reply
              .status(410)
              .type('text/html; charset=utf-8')
              .send(
                '<!doctype html><meta name=viewport content="width=device-width"><body style="font-family:sans-serif;padding:24px"><h3>This link has expired</h3><p>Ask Billing Baba AI on WhatsApp for a new upload link.</p>',
              );
          }
          return reply
            .header('cache-control', 'no-store')
            .header('referrer-policy', 'no-referrer')
            .type('text/html; charset=utf-8')
            .send(UPLOAD_PAGE);
        });

        up.put(
          '/upload/:token',
          { bodyLimit: 4 * 1024 ** 3 },
          async (request, reply) => {
            const { token } = z
              .object({ token: z.string().max(2000) })
              .parse(request.params);
            const claims = claimsFor(token);
            if (!claims)
              return reply
                .status(410)
                .send({ error: 'This link has expired.' });
            const blocked = await planBlocks(claims.accountId);
            if (blocked) return reply.status(403).send({ error: blocked });
            const q = z
              .object({
                name: z.string().min(1).max(200),
                type: z.string().max(100).default('application/octet-stream'),
              })
              .parse(request.query);
            const size = Number(request.headers['content-length']);
            if (!Number.isFinite(size) || size <= 0)
              return reply.status(411).send({ error: 'Empty file.' });
            const result = await service.saveStream(claims, {
              body: request.body as AsyncIterable<Uint8Array>,
              declaredSize: size,
              mimeType:
                q.type.split(';')[0]?.trim().toLowerCase() ||
                'application/octet-stream',
              originalName: q.name,
            });
            if (!result.ok) {
              const message =
                result.reason === 'quota' && result.usage
                  ? `Your Drive is full: this file is ${formatBytes(size)} but only ${formatBytes(result.usage.freeBytes)} is free (limit ${formatBytes(result.usage.quotaBytes)}).`
                  : result.reason === 'blocked_type'
                    ? 'Programs and installers cannot be stored.'
                    : 'The upload failed. Please try again.';
              void notify(claims.phoneE164, `❌ ${message}`).catch(() => {});
              return reply
                .status(result.reason === 'quota' ? 413 : 400)
                .send({ error: message });
            }
            const used = `Drive: ${formatBytes(result.usage.usedBytes)} of ${formatBytes(result.usage.quotaBytes)} used (${result.usage.percent}%).`;
            void notify(
              claims.phoneE164,
              `✅ Saved to your Drive: "${result.file.title}" (${formatBytes(result.file.fileSize)}).\n${used}${result.warning ? `\n⚠️ ${result.warning}` : ''}`,
            ).catch(() => {});
            return reply.send({
              ok: true,
              title: result.file.title,
              size: result.file.fileSize,
            });
          },
        );
      });
    }
  };
}
