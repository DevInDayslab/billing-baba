import type { FastifyPluginAsync, FastifyRequest } from 'fastify';
import { ZodError, type ZodType } from 'zod';
import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { sendData, sendPaginated } from '../../shared/http/response';
import { getSharedNotificationService } from '../notifications/notification-service.factory';
import {
  AdminLicenceService,
  getAccountDetail,
  listAccounts,
} from './admin.accounts.service';
import { getAccountAi, getAiOverview } from './admin.ai.service';
import { listAuditLogs } from './admin.audit-service';
import { AdminAuthService, toPublicAdmin } from './admin.auth.service';
import { AdminCouponService } from './admin.coupons.service';
import { AdminPasswordResetService } from './admin.password-reset.service';
import {
  adminActor,
  createAdminGuard,
  readAdminToken,
} from './admin.middleware';
import {
  exportRenewalLeadsCsv,
  listContacts,
  listOfferableCoupons,
  listRenewalLeads,
  logContact,
  sendRenewalReminder,
} from './admin.outreach.service';
import {
  ADMIN_PERMISSION_META,
  ADMIN_PERMISSIONS,
  ALL_ADMIN_PERMISSIONS,
} from './admin.permissions';
import {
  getReferralOverview,
  listReferrals,
  updateReferralSettings,
  adjustReferralReward,
} from './admin.referrals.service';
import { AdminRepository } from './admin.repository';
import {
  loadRenewalReminderSettings,
  updateRenewalReminderSettings,
} from './renewal-reminder.scheduler';
import * as schema from './admin.schema';
import { getDashboardSummary } from './admin.stats.service';
import { AdminUsersService } from './admin.users.service';

function parse<T>(validator: ZodType<T>, value: unknown): T {
  try {
    return validator.parse(value);
  } catch (error) {
    if (error instanceof ZodError) {
      const details: Record<string, string[]> = {};
      for (const issue of error.issues) {
        const key = issue.path.join('.') || 'body';
        details[key] = [...(details[key] ?? []), issue.message];
      }
      throw new AppError('VALIDATION_ERROR', 'Invalid request', 400, details);
    }
    throw error;
  }
}

function requireDb() {
  const db = getDb();
  if (!db) {
    throw new AppError(
      'DATABASE_NOT_CONFIGURED',
      'Database is not configured',
      503,
    );
  }
  return db;
}

function principalOf(request: FastifyRequest) {
  if (!request.admin) throw new AppError('UNAUTHORIZED', 'Not signed in.', 401);
  return request.admin;
}

/** Everything under `/admin`. Every non-auth route declares the permission it needs. */
export const createAdminRoutes = (config: AppConfig): FastifyPluginAsync => {
  const guard = createAdminGuard(config.admin);

  return async (app) => {
    const adminConfig = () => {
      if (!config.admin) {
        throw new AppError(
          'ADMIN_NOT_CONFIGURED',
          'Admin panel is not configured on this server.',
          503,
        );
      }
      return config.admin;
    };
    const auth = () => new AdminAuthService(requireDb(), adminConfig());

    // ---- Auth (public entry points; bounded by lockout + short-lived tokens) ----
    app.post('/auth/login', async (request, reply) => {
      const body = parse(schema.loginBodySchema, request.body);
      return sendData(
        reply,
        await auth().login(body.email, body.password, adminActor(request)),
      );
    });

    app.post('/auth/forgot-password', async (request, reply) => {
      const body = parse(schema.forgotPasswordBodySchema, request.body);
      await new AdminPasswordResetService(requireDb(), adminConfig()).request(
        body.email,
        adminActor(request),
      );
      return sendData(reply, { sent: true });
    });

    app.post('/auth/reset-password', async (request, reply) => {
      const body = parse(schema.resetPasswordWithTokenBodySchema, request.body);
      await new AdminPasswordResetService(requireDb(), adminConfig()).reset(
        body.token,
        body.password,
        adminActor(request),
      );
      return sendData(reply, { reset: true });
    });

    app.post('/auth/refresh', async (request, reply) => {
      const payload = readAdminToken(request, adminConfig(), 'session');
      return sendData(reply, await auth().refresh(payload));
    });

    const sessionOnly = { preHandler: guard({ allowPasswordChange: true }) };
    app.get('/auth/me', sessionOnly, async (request, reply) =>
      sendData(reply, toPublicAdmin(principalOf(request))),
    );
    app.post('/auth/change-password', sessionOnly, async (request, reply) => {
      const body = parse(schema.changePasswordBodySchema, request.body);
      return sendData(
        reply,
        await auth().changePassword(
          principalOf(request),
          body.currentPassword,
          body.newPassword,
          adminActor(request),
        ),
      );
    });

    // ---- Dashboard ----
    app.get(
      '/dashboard',
      { preHandler: guard({ permissions: ['dashboard.view'] }) },
      async (request, reply) => {
        const query = parse(schema.dashboardQuerySchema, request.query);
        const includeRevenue =
          principalOf(request).permissions.has('revenue.view');
        return sendData(
          reply,
          await getDashboardSummary(
            requireDb(),
            query.range as 7 | 30 | 90,
            includeRevenue,
          ),
        );
      },
    );

    // ---- Accounts & licences ----
    app.get(
      '/ai/overview',
      { preHandler: guard({ permissions: ['ai.view'] }) },
      async (request, reply) => {
        const query = parse(schema.aiRangeQuerySchema, request.query);
        return sendData(
          reply,
          await getAiOverview(
            requireDb(),
            query.range,
            principalOf(request).permissions.has('revenue.view'),
          ),
        );
      },
    );
    app.get(
      '/accounts/:id/ai',
      { preHandler: guard({ permissions: ['ai.view'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        return sendData(
          reply,
          await getAccountAi(
            requireDb(),
            id,
            principalOf(request).permissions.has('revenue.view'),
          ),
        );
      },
    );
    app.get(
      '/accounts',
      { preHandler: guard({ permissions: ['accounts.view'] }) },
      async (request, reply) => {
        const query = parse(schema.accountListQuerySchema, request.query);
        const { rows, total } = await listAccounts(
          requireDb(),
          query,
          principalOf(request).permissions.has('ai.view'),
        );
        return sendPaginated(reply, rows, {
          page: query.page,
          limit: query.limit,
          total,
        });
      },
    );

    app.get(
      '/accounts/:id',
      { preHandler: guard({ permissions: ['accounts.view'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const db = requireDb();
        const detail = await getAccountDetail(db, id);
        // Viewing a customer's contact details is itself auditable.
        await new AdminRepository(db).insertAudit(adminActor(request), {
          action: 'account.view',
          resourceType: 'account',
          resourceId: id,
          summary: 'Viewed account details',
        });
        return sendData(reply, detail);
      },
    );

    app.get(
      '/licences/expiring',
      { preHandler: guard({ permissions: ['licences.view'] }) },
      async (request, reply) => {
        const query = parse(schema.expiringQuerySchema, request.query);
        const { rows, total } = await listRenewalLeads(
          requireDb(),
          query,
          principalOf(request),
        );
        return sendPaginated(reply, rows, {
          page: query.page,
          limit: query.limit,
          total,
        });
      },
    );

    app.get(
      '/licences/expiring.csv',
      {
        preHandler: guard({
          permissions: ['licences.view', 'outreach.export'],
        }),
      },
      async (request, reply) => {
        const query = parse(schema.exportQuerySchema, request.query);
        const csv = await exportRenewalLeadsCsv(
          requireDb(),
          { ...query, page: 1, limit: 5000 },
          principalOf(request),
          adminActor(request),
        );
        return reply
          .header('content-type', 'text/csv; charset=utf-8')
          .header(
            'content-disposition',
            `attachment; filename="licence-${query.window}-${new Date().toISOString().slice(0, 10)}.csv"`,
          )
          .header('cache-control', 'no-store')
          .send(csv);
      },
    );

    // ---- Renewal outreach ----
    app.get(
      '/accounts/:id/contacts',
      { preHandler: guard({ permissions: ['outreach.view'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        return sendData(reply, await listContacts(requireDb(), id));
      },
    );
    app.post(
      '/accounts/:id/contacts',
      { preHandler: guard({ permissions: ['outreach.log'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.logContactBodySchema, request.body);
        return sendData(
          reply,
          await logContact(
            requireDb(),
            principalOf(request),
            adminActor(request),
            { accountId: id, ...body },
          ),
          201,
        );
      },
    );
    app.post(
      '/accounts/:id/renewal-reminder',
      { preHandler: guard({ permissions: ['outreach.send'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        return sendData(
          reply,
          await sendRenewalReminder(
            requireDb(),
            getSharedNotificationService(config),
            principalOf(request),
            adminActor(request),
            id,
          ),
        );
      },
    );
    app.get(
      '/outreach/reminder-settings',
      { preHandler: guard({ permissions: ['outreach.view'] }) },
      async (_request, reply) =>
        sendData(reply, await loadRenewalReminderSettings(requireDb())),
    );
    app.patch(
      '/outreach/reminder-settings',
      { preHandler: guard({ permissions: ['outreach.send'] }) },
      async (request, reply) => {
        const body = parse(
          schema.updateRenewalReminderSettingsBodySchema,
          request.body,
        );
        return sendData(
          reply,
          await updateRenewalReminderSettings(
            requireDb(),
            adminActor(request),
            body,
          ),
        );
      },
    );
    app.get(
      '/outreach/coupons',
      { preHandler: guard({ permissions: ['outreach.log'] }) },
      async (_request, reply) =>
        sendData(reply, await listOfferableCoupons(requireDb())),
    );

    app.post(
      '/accounts/:id/licence/activate',
      { preHandler: guard({ permissions: ['licences.activate'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.activateBodySchema, request.body);
        return sendData(
          reply,
          await new AdminLicenceService(requireDb()).activate(
            adminActor(request),
            { accountId: id, ...body },
          ),
          201,
        );
      },
    );
    app.post(
      '/accounts/:id/licence/extend',
      { preHandler: guard({ permissions: ['licences.extend'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.extendBodySchema, request.body);
        return sendData(
          reply,
          await new AdminLicenceService(requireDb()).extend(
            adminActor(request),
            { accountId: id, ...body },
          ),
        );
      },
    );
    app.post(
      '/accounts/:id/licence/revoke',
      { preHandler: guard({ permissions: ['licences.revoke'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.revokeBodySchema, request.body);
        return sendData(
          reply,
          await new AdminLicenceService(requireDb()).revoke(
            adminActor(request),
            { accountId: id, ...body },
          ),
        );
      },
    );

    // ---- Coupons ----
    app.get(
      '/coupons',
      { preHandler: guard({ permissions: ['coupons.view'] }) },
      async (request, reply) => {
        const { q } = parse(schema.searchQuerySchema, request.query);
        return sendData(
          reply,
          await new AdminCouponService(requireDb()).list(q),
        );
      },
    );
    app.get(
      '/coupons/:id',
      { preHandler: guard({ permissions: ['coupons.view'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        return sendData(
          reply,
          await new AdminCouponService(requireDb()).get(id),
        );
      },
    );
    app.post(
      '/coupons',
      { preHandler: guard({ permissions: ['coupons.manage'] }) },
      async (request, reply) => {
        const body = parse(schema.createCouponBodySchema, request.body);
        return sendData(
          reply,
          await new AdminCouponService(requireDb()).create(
            adminActor(request),
            body,
          ),
          201,
        );
      },
    );
    app.patch(
      '/coupons/:id',
      { preHandler: guard({ permissions: ['coupons.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.updateCouponBodySchema, request.body);
        return sendData(
          reply,
          await new AdminCouponService(requireDb()).update(
            adminActor(request),
            id,
            body,
          ),
        );
      },
    );
    app.post(
      '/coupons/:id/deactivate',
      { preHandler: guard({ permissions: ['coupons.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        return sendData(
          reply,
          await new AdminCouponService(requireDb()).update(
            adminActor(request),
            id,
            { isActive: false },
          ),
        );
      },
    );

    // ---- Admin users & roles ----
    app.get(
      '/admins',
      { preHandler: guard({ permissions: ['admins.view'] }) },
      async (request, reply) => {
        const { q } = parse(schema.searchQuerySchema, request.query);
        return sendData(
          reply,
          await new AdminUsersService(requireDb()).listUsers(q),
        );
      },
    );
    app.post(
      '/admins',
      { preHandler: guard({ permissions: ['admins.manage'] }) },
      async (request, reply) => {
        const body = parse(schema.createAdminBodySchema, request.body);
        return sendData(
          reply,
          await new AdminUsersService(requireDb()).createUser(
            principalOf(request),
            adminActor(request),
            body,
          ),
          201,
        );
      },
    );
    app.patch(
      '/admins/:id',
      { preHandler: guard({ permissions: ['admins.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.updateAdminBodySchema, request.body);
        return sendData(
          reply,
          await new AdminUsersService(requireDb()).updateUser(
            principalOf(request),
            adminActor(request),
            id,
            body,
          ),
        );
      },
    );
    app.post(
      '/admins/:id/reset-password',
      { preHandler: guard({ permissions: ['admins.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.resetPasswordBodySchema, request.body);
        await new AdminUsersService(requireDb()).resetPassword(
          principalOf(request),
          adminActor(request),
          id,
          body.password,
        );
        return sendData(reply, { ok: true });
      },
    );

    app.post(
      '/admins/:id/revoke-sessions',
      { preHandler: guard({ permissions: ['admins.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        await new AdminUsersService(requireDb()).revokeSessions(
          principalOf(request),
          adminActor(request),
          id,
        );
        return sendData(reply, { ok: true });
      },
    );
    app.delete(
      '/roles/:id',
      { preHandler: guard({ permissions: ['roles.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        await new AdminUsersService(requireDb()).deleteRole(
          principalOf(request),
          adminActor(request),
          id,
        );
        return sendData(reply, { ok: true });
      },
    );
    app.get(
      '/roles',
      { preHandler: guard({ permissions: ['admins.view'] }) },
      async (_request, reply) =>
        sendData(reply, {
          roles: await new AdminUsersService(requireDb()).listRoles(),
          permissions: ALL_ADMIN_PERMISSIONS.map((key) => ({
            key,
            description: ADMIN_PERMISSIONS[key],
            ...ADMIN_PERMISSION_META[key],
          })),
        }),
    );
    app.post(
      '/roles',
      { preHandler: guard({ permissions: ['roles.manage'] }) },
      async (request, reply) => {
        const body = parse(schema.createRoleBodySchema, request.body);
        return sendData(
          reply,
          await new AdminUsersService(requireDb()).createRole(
            principalOf(request),
            adminActor(request),
            body,
          ),
          201,
        );
      },
    );
    app.patch(
      '/roles/:id',
      { preHandler: guard({ permissions: ['roles.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.updateRoleBodySchema, request.body);
        return sendData(
          reply,
          await new AdminUsersService(requireDb()).updateRole(
            principalOf(request),
            adminActor(request),
            id,
            body,
          ),
        );
      },
    );

    // ---- Referrals ----
    app.get(
      '/referrals',
      { preHandler: guard({ permissions: ['referrals.view'] }) },
      async (request, reply) => {
        const query = parse(schema.referralListQuerySchema, request.query);
        const { rows, total } = await listReferrals(requireDb(), query);
        return sendPaginated(reply, rows, {
          page: query.page,
          limit: query.limit,
          total,
        });
      },
    );
    app.get(
      '/referrals/overview',
      { preHandler: guard({ permissions: ['referrals.view'] }) },
      async (_request, reply) =>
        sendData(reply, await getReferralOverview(requireDb())),
    );
    app.patch(
      '/referrals/settings',
      { preHandler: guard({ permissions: ['referrals.manage'] }) },
      async (request, reply) => {
        const body = parse(
          schema.updateReferralSettingsBodySchema,
          request.body,
        );
        return sendData(
          reply,
          await updateReferralSettings(requireDb(), adminActor(request), body),
        );
      },
    );

    app.post(
      '/referrals/:id/reward',
      { preHandler: guard({ permissions: ['referrals.manage'] }) },
      async (request, reply) => {
        const { id } = parse(schema.idParamsSchema, request.params);
        const body = parse(schema.adjustReferralRewardBodySchema, request.body);
        return sendData(
          reply,
          await adjustReferralReward(requireDb(), adminActor(request), {
            referralId: id,
            ...body,
          }),
        );
      },
    );

    // ---- Audit log ----
    app.get(
      '/audit-logs',
      { preHandler: guard({ permissions: ['audit.view'] }) },
      async (request, reply) => {
        const query = parse(schema.auditQuerySchema, request.query);
        const { rows, total } = await listAuditLogs(requireDb(), query);
        return sendPaginated(reply, rows, {
          page: query.page,
          limit: query.limit,
          total,
        });
      },
    );
  };
};
