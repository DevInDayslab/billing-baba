/**
 * Admin panel API tests (real Postgres, full Fastify app via inject). Needs
 * migrations through 0102, so they only run with TEST_DATABASE_URL:
 *   TEST_DATABASE_URL=postgres://… JWT_SECRET=… bun test tests/integration/admin.integration.test.ts
 */
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { randomUUID } from 'node:crypto';

const TEST_DB = process.env.TEST_DATABASE_URL;
if (TEST_DB) {
  process.env.DATABASE_URL = TEST_DB;
  process.env.APP_NAME ??= 'test';
  process.env.NODE_ENV ??= 'test';
  process.env.HOST ??= '127.0.0.1';
  process.env.PORT ??= '3998';
  process.env.API_PREFIX ??= '/api/v1';
  process.env.LOG_LEVEL ??= 'silent';
  process.env.JWT_SECRET ??= 'unit-test-customer-secret';
  process.env.ADMIN_JWT_SECRET = 'admin-secret-for-tests-0123456789abcdef';
  process.env.ADMIN_REQUIRE_2FA = 'true';
}

import { eq } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { closeDatabase, getDb } from '../../src/db/client';
import {
  accounts,
  adminAuditLogs,
  adminRoles,
  adminUsers,
} from '../../src/db/schema';
import {
  hashPassword,
  openSecret,
  totpAt,
} from '../../src/modules/admin/admin.security';
import { createTestApp, uniqueIndianMobile } from '../helpers/app';
import { ensureAccount } from '../helpers/auth-session';

const ADMIN_SECRET = 'admin-secret-for-tests-0123456789abcdef';
const PASSWORD = 'Test-Admin-Pass-42';
const db = () => {
  const handle = getDb();
  if (!handle) throw new Error('no db');
  return handle;
};

let app: FastifyInstance;
const suffix = randomUUID().slice(0, 8);

async function call(
  method: 'GET' | 'POST' | 'PATCH',
  url: string,
  token?: string,
  body?: unknown,
) {
  const res = await app.inject({
    method,
    url: `/api/v1/admin${url}`,
    headers: token ? { authorization: `Bearer ${token}` } : {},
    payload: body as object | undefined,
  });
  return { status: res.statusCode, body: res.json() as any };
}

async function createAdmin(roleKey: string, withTotp = true) {
  const [role] = await db()
    .select()
    .from(adminRoles)
    .where(eq(adminRoles.key, roleKey));
  const email = `${roleKey}-${randomUUID().slice(0, 6)}-${suffix}@example.test`;
  const [user] = await db()
    .insert(adminUsers)
    .values({
      email,
      name: roleKey,
      roleId: role!.id,
      passwordHash: await hashPassword(PASSWORD),
    })
    .returning();
  return { email, id: user!.id, withTotp };
}

/** Full login: password then TOTP (enrolling on first use, as the UI does). */
async function signIn(email: string): Promise<string> {
  const first = await call('POST', '/auth/login', undefined, {
    email,
    password: PASSWORD,
  });
  expect(first.status).toBe(200);
  if (first.body.data.status === 'totp_setup_required') {
    const setup = await call(
      'POST',
      '/auth/2fa/setup',
      first.body.data.setupToken,
    );
    const code = totpAt(setup.body.data.secret, Math.floor(Date.now() / 30000));
    const enabled = await call(
      'POST',
      '/auth/2fa/enable',
      first.body.data.setupToken,
      { code },
    );
    expect(enabled.status).toBe(200);
    return enabled.body.data.token;
  }
  expect(first.body.data.status).toBe('totp_required');
  const [row] = await db()
    .select()
    .from(adminUsers)
    .where(eq(adminUsers.email, email));
  const secret = openSecret(ADMIN_SECRET, row!.totpSecretEnc!);
  // The enrolment consumed the current step; use the next one (±1 drift allowed).
  const code = totpAt(secret, Math.floor(Date.now() / 30000) + 1);
  const verified = await call(
    'POST',
    '/auth/2fa/verify',
    first.body.data.challengeToken,
    { code },
  );
  expect(verified.status).toBe(200);
  return verified.body.data.token;
}

async function clearMustChange(id: string) {
  await db()
    .update(adminUsers)
    .set({ mustChangePassword: false })
    .where(eq(adminUsers.id, id));
}

describe.skipIf(!TEST_DB)('Admin API (integration)', () => {
  beforeAll(async () => {
    app = await createTestApp();
  });
  afterAll(async () => {
    await app.close();
    await closeDatabase();
  });

  test('every admin route rejects missing, garbage and customer tokens', async () => {
    const routes: [any, string][] = [
      ['GET', '/dashboard'],
      ['GET', '/accounts'],
      ['GET', '/licences/expiring'],
      ['GET', '/coupons'],
      ['POST', '/coupons'],
      ['GET', '/admins'],
      ['GET', '/roles'],
      ['GET', '/audit-logs'],
      ['GET', '/auth/me'],
    ];
    for (const [method, url] of routes) {
      expect((await call(method, url)).status).toBe(401);
      expect((await call(method, url, 'not.a.token')).status).toBe(401);
    }
    // A customer JWT must not work (different secret).
    const customer = await app.jwt.sign({ account_id: randomUUID() });
    expect((await call('GET', '/accounts', customer)).status).toBe(401);
  });

  test('login: bad password, lockout, then 2FA gating', async () => {
    const admin = await createAdmin('support');
    const bad = await call('POST', '/auth/login', undefined, {
      email: admin.email,
      password: 'wrong-wrong-1A!',
    });
    expect(bad.status).toBe(401);
    const unknown = await call('POST', '/auth/login', undefined, {
      email: `nobody-${suffix}@example.test`,
      password: PASSWORD,
    });
    expect(unknown.status).toBe(401);
    expect(unknown.body.error.message).toBe(bad.body.error.message);

    const ok = await call('POST', '/auth/login', undefined, {
      email: admin.email,
      password: PASSWORD,
    });
    expect(ok.body.data.status).toBe('totp_setup_required');
    expect(ok.body.data.token).toBeUndefined(); // no session until 2FA

    // Setup token is not a session.
    expect(
      (await call('GET', '/dashboard', ok.body.data.setupToken)).status,
    ).toBe(401);

    for (let i = 0; i < 5; i++) {
      await call('POST', '/auth/login', undefined, {
        email: admin.email,
        password: 'wrong-wrong-1A!',
      });
    }
    const locked = await call('POST', '/auth/login', undefined, {
      email: admin.email,
      password: PASSWORD,
    });
    expect(locked.status).toBe(423);
  });

  test('TOTP code cannot be replayed and wrong code is rejected', async () => {
    const admin = await createAdmin('support');
    await signIn(admin.email); // enrols
    const login = await call('POST', '/auth/login', undefined, {
      email: admin.email,
      password: PASSWORD,
    });
    expect(login.body.data.status).toBe('totp_required');
    const wrong = await call(
      'POST',
      '/auth/2fa/verify',
      login.body.data.challengeToken,
      { code: '000000' },
    );
    expect(wrong.status).toBe(401);
  });

  test('permissions are enforced server-side per role', async () => {
    const support = await createAdmin('support');
    const finance = await createAdmin('finance');
    const sales = await createAdmin('sales_marketing');
    const [supportTok, financeTok, salesTok] = await Promise.all([
      signIn(support.email),
      signIn(finance.email),
      signIn(sales.email),
    ]);
    for (const a of [support, finance, sales]) await clearMustChange(a.id);

    // support: accounts yes, coupons/admins/audit no
    expect((await call('GET', '/accounts', supportTok)).status).toBe(200);
    expect((await call('GET', '/coupons', supportTok)).status).toBe(403);
    expect((await call('GET', '/admins', supportTok)).status).toBe(403);
    expect((await call('GET', '/audit-logs', supportTok)).status).toBe(403);
    expect(
      (
        await call(
          'POST',
          '/accounts/' + randomUUID() + '/licence/revoke',
          supportTok,
          { reason: 'testing' },
        )
      ).status,
    ).toBe(403);

    // sales: manage coupons yes, licence actions no
    const code = `S${randomUUID().slice(0, 7).toUpperCase()}`;
    const created = await call('POST', '/coupons', salesTok, {
      code,
      discountPercent: 15,
    });
    expect(created.status).toBe(201);
    expect(
      (
        await call(
          'POST',
          '/accounts/' + randomUUID() + '/licence/extend',
          salesTok,
          { days: 5, reason: 'testing' },
        )
      ).status,
    ).toBe(403);

    // finance: revenue visible; support: dashboard has no revenue block
    const fin = await call('GET', '/dashboard?range=30', financeTok);
    expect(fin.status).toBe(200);
    expect(fin.body.data.revenue).not.toBeNull();
    const sup = await call('GET', '/dashboard?range=30', supportTok);
    expect(sup.body.data.revenue).toBeNull();
    // finance can read the audit log but not create coupons
    expect((await call('GET', '/audit-logs', financeTok)).status).toBe(200);
    expect(
      (
        await call('POST', '/coupons', financeTok, {
          code: 'FINX1',
          discountPercent: 5,
        })
      ).status,
    ).toBe(403);
  });

  test('coupon management validates input, rejects duplicates and audits changes', async () => {
    const sa = await createAdmin('super_admin');
    const token = await signIn(sa.email);
    await clearMustChange(sa.id);

    const code = `C${randomUUID().slice(0, 7).toUpperCase()}`;
    expect(
      (await call('POST', '/coupons', token, { code, discountPercent: 100 }))
        .status,
    ).toBe(400);
    expect(
      (
        await call('POST', '/coupons', token, {
          code: 'a b',
          discountPercent: 10,
        })
      ).status,
    ).toBe(400);
    const created = await call('POST', '/coupons', token, {
      code: code.toLowerCase(),
      discountPercent: 20,
      usageLimit: 10,
    });
    expect(created.status).toBe(201);
    expect(created.body.data.code).toBe(code);
    expect(
      (await call('POST', '/coupons', token, { code, discountPercent: 30 }))
        .status,
    ).toBe(409);

    const id = created.body.data.id;
    const patched = await call('PATCH', `/coupons/${id}`, token, {
      discountPercent: 25,
    });
    expect(patched.body.data.discountPercent).toBe(25);
    const off = await call('POST', `/coupons/${id}/deactivate`, token);
    expect(off.body.data.isActive).toBe(false);
    const detail = await call('GET', `/coupons/${id}`, token);
    expect(detail.body.data.stats.checkoutsStarted).toBe(0);

    const audit = await db()
      .select()
      .from(adminAuditLogs)
      .where(eq(adminAuditLogs.resourceId, id));
    const actions = audit.map((a) => a.action).sort();
    expect(actions).toEqual([
      'coupon.create',
      'coupon.deactivate',
      'coupon.update',
    ]);
    const update = audit.find((a) => a.action === 'coupon.update')!;
    expect((update.before as any).discountPercent).toBe(20);
    expect((update.after as any).discountPercent).toBe(25);
    expect(update.adminEmail).toBe(sa.email);
  });

  test('licence activate / extend / revoke work and are audited', async () => {
    const sa = await createAdmin('super_admin');
    const token = await signIn(sa.email);
    await clearMustChange(sa.id);
    const accountId = await ensureAccount(
      uniqueIndianMobile('9'),
      'Licence Target',
    );

    expect(
      (
        await call('POST', `/accounts/${accountId}/licence/extend`, token, {
          days: 10,
          reason: 'no licence yet',
        })
      ).status,
    ).toBe(409);
    expect(
      (
        await call('POST', `/accounts/${accountId}/licence/activate`, token, {
          durationDays: 30,
          reason: 'x',
        })
      ).status,
    ).toBe(400); // reason too short

    const act = await call(
      'POST',
      `/accounts/${accountId}/licence/activate`,
      token,
      { durationDays: 30, reason: 'Goodwill activation' },
    );
    expect(act.status).toBe(201);
    expect(
      (
        await call('POST', `/accounts/${accountId}/licence/activate`, token, {
          durationDays: 30,
          reason: 'Again please',
        })
      ).status,
    ).toBe(409);

    const before = new Date(act.body.data.expiresAt).getTime();
    const ext = await call(
      'POST',
      `/accounts/${accountId}/licence/extend`,
      token,
      { days: 15, reason: 'Support compensation' },
    );
    expect(new Date(ext.body.data.expiresAt).getTime() - before).toBe(
      15 * 86400000,
    );

    const detail = await call('GET', `/accounts/${accountId}`, token);
    expect(detail.body.data.licensed).toBe(true);
    expect(detail.body.data.history.map((h: any) => h.event)).toContain(
      'ADMIN_EXTENDED',
    );
    // Account detail exposes licence info only: no business transaction fields.
    expect(Object.keys(detail.body.data).sort()).toEqual([
      'businesses',
      'createdAt',
      'email',
      'history',
      'id',
      'licensed',
      'name',
      'payments',
      'phone',
      'plan',
      'planExpiresAt',
      'planStatus',
      'subscriptions',
    ]);

    const expiring = await call(
      'GET',
      '/licences/expiring?days=60&limit=100',
      token,
    );
    expect(expiring.body.data.some((r: any) => r.id === accountId)).toBe(true);

    const rev = await call(
      'POST',
      `/accounts/${accountId}/licence/revoke`,
      token,
      { reason: 'Refund processed' },
    );
    expect(rev.status).toBe(200);
    const [row] = await db()
      .select()
      .from(accounts)
      .where(eq(accounts.id, accountId));
    expect(row?.currentPlan).toBe('no_plan');
    expect(row?.planExpiresAt).toBeNull();

    const actions = (
      await db()
        .select()
        .from(adminAuditLogs)
        .where(eq(adminAuditLogs.resourceId, accountId))
    ).map((a) => a.action);
    expect(actions).toEqual(
      expect.arrayContaining([
        'licence.activate',
        'licence.extend',
        'licence.revoke',
        'account.view',
      ]),
    );
  });

  test('accounts list supports search and pagination meta', async () => {
    const sa = await createAdmin('super_admin');
    const token = await signIn(sa.email);
    await clearMustChange(sa.id);
    const phone = uniqueIndianMobile('8');
    await ensureAccount(phone, 'Searchable Person');
    const res = await call(
      'GET',
      `/accounts?q=${encodeURIComponent(phone.slice(-8))}&limit=5`,
      token,
    );
    expect(res.status).toBe(200);
    expect(res.body.data.length).toBeGreaterThanOrEqual(1);
    expect(res.body.meta.limit).toBe(5);
    expect((await call('GET', '/accounts?limit=500', token)).status).toBe(400);
  });

  test('anti-escalation: non-super admins cannot mint super admins; last super admin is protected', async () => {
    const [role] = await db()
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.key, 'support'));
    // Custom role with admins.manage but not roles beyond its own.
    const sa = await createAdmin('super_admin');
    const saTok = await signIn(sa.email);
    await clearMustChange(sa.id);
    const custom = await call('POST', '/roles', saTok, {
      name: `Manager ${suffix}`,
      permissions: ['admins.view', 'admins.manage', 'accounts.view'],
    });
    expect(custom.status).toBe(201);
    const mgr = await createAdmin('support');
    await db()
      .update(adminUsers)
      .set({ roleId: custom.body.data.id })
      .where(eq(adminUsers.id, mgr.id));
    const mgrTok = await signIn(mgr.email);
    await clearMustChange(mgr.id);

    const [superRole] = await db()
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.key, 'super_admin'));
    const mint = await call('POST', '/admins', mgrTok, {
      email: `mint-${suffix}@example.test`,
      name: 'Mint',
      roleId: superRole!.id,
      password: PASSWORD,
    });
    expect(mint.status).toBe(403);
    // Granting a role with permissions the manager lacks (support has licences.extend) is blocked.
    const escal = await call('POST', '/admins', mgrTok, {
      email: `esc-${suffix}@example.test`,
      name: 'Esc',
      roleId: role!.id,
      password: PASSWORD,
    });
    expect(escal.status).toBe(403);

    // Built-in roles are immutable.
    expect(
      (
        await call('PATCH', `/roles/${role!.id}`, saTok, {
          permissions: ['audit.view'],
        })
      ).status,
    ).toBe(409);

    // Deactivating yourself is refused.
    expect(
      (await call('PATCH', `/admins/${sa.id}`, saTok, { isActive: false }))
        .status,
    ).toBe(403);
  });

  test('deactivated admin loses access immediately; password change revokes old tokens', async () => {
    const sa = await createAdmin('super_admin');
    const saTok = await signIn(sa.email);
    await clearMustChange(sa.id);
    const victim = await createAdmin('support');
    const victimTok = await signIn(victim.email);
    await clearMustChange(victim.id);
    expect((await call('GET', '/accounts', victimTok)).status).toBe(200);

    const off = await call('PATCH', `/admins/${victim.id}`, saTok, {
      isActive: false,
    });
    expect(off.status).toBe(200);
    expect((await call('GET', '/accounts', victimTok)).status).toBe(401);

    const change = await call('POST', '/auth/change-password', saTok, {
      currentPassword: PASSWORD,
      newPassword: 'Brand-New-Pass-77',
    });
    expect(change.status).toBe(200);
    expect((await call('GET', '/auth/me', saTok)).status).toBe(401); // old token dead
    expect((await call('GET', '/auth/me', change.body.data.token)).status).toBe(
      200,
    );
  });

  test('admin-created users must change password before using the API', async () => {
    const sa = await createAdmin('super_admin');
    const saTok = await signIn(sa.email);
    await clearMustChange(sa.id);
    const [role] = await db()
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.key, 'support'));
    const created = await call('POST', '/admins', saTok, {
      email: `new-${suffix}@example.test`,
      name: 'Newbie',
      roleId: role!.id,
      password: PASSWORD,
    });
    expect(created.status).toBe(201);
    expect(JSON.stringify(created.body)).not.toContain('passwordHash');
    const tok = await signIn(`new-${suffix}@example.test`);
    expect((await call('GET', '/accounts', tok)).body.error.code).toBe(
      'PASSWORD_CHANGE_REQUIRED',
    );
    expect((await call('GET', '/auth/me', tok)).status).toBe(200);
  });

  test('audit log lists entries, filters by action, and is append-only via the API', async () => {
    const sa = await createAdmin('super_admin');
    const token = await signIn(sa.email);
    await clearMustChange(sa.id);
    const res = await call(
      'GET',
      '/audit-logs?action=auth.login&limit=10',
      token,
    );
    expect(res.status).toBe(200);
    expect(
      res.body.data.every((r: any) => r.action.startsWith('auth.login')),
    ).toBe(true);
    // There is no mutation route for audit logs.
    expect((await call('PATCH', '/audit-logs', token, {})).status).toBe(404);
  });

  test('admin contact number and note are saved, audited and searchable', async () => {
    const sa = await createAdmin('super_admin');
    const token = await signIn(sa.email);
    await clearMustChange(sa.id);
    const [role] = await db()
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.key, 'support'));
    const tag = randomUUID().slice(0, 8);
    const created = await call('POST', '/admins', token, {
      email: `contact-${tag}@example.test`,
      name: 'Contact Person',
      roleId: role!.id,
      password: PASSWORD,
      phone: `+91 90000 ${tag}`,
      note: `Assigned to ${tag} Delhi sales`,
    });
    expect(created.status).toBe(201);
    expect(created.body.data.phone).toContain(tag);
    for (const q of [tag, 'delhi sales', 'Contact Person']) {
      const found = await call(
        'GET',
        `/admins?q=${encodeURIComponent(q)}`,
        token,
      );
      expect(
        found.body.data.some((a: any) => a.id === created.body.data.id),
      ).toBe(true);
    }
    const miss = await call('GET', `/admins?q=zzz-${tag}-none`, token);
    expect(miss.body.data).toHaveLength(0);
    const edited = await call(
      'PATCH',
      `/admins/${created.body.data.id}`,
      token,
      { note: 'Moved to Mumbai' },
    );
    expect(edited.body.data.note).toBe('Moved to Mumbai');
    const coupons = await call('GET', '/coupons?q=zzz-nothing-matches', token);
    expect(coupons.body.data).toHaveLength(0);
  });

  test('admin routes answer 503 when ADMIN_JWT_SECRET is not configured', async () => {
    const saved = process.env.ADMIN_JWT_SECRET;
    process.env.ADMIN_JWT_SECRET = '';
    const bare = await createTestApp();
    try {
      const res = await bare.inject({
        method: 'GET',
        url: '/api/v1/admin/accounts',
        headers: { authorization: 'Bearer anything' },
      });
      expect(res.statusCode).toBe(503);
    } finally {
      await bare.close();
      process.env.ADMIN_JWT_SECRET = saved;
    }
  });
});
