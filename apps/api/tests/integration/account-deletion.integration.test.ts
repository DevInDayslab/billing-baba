import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
import {
  ACCOUNT_DELETION_GRACE_DAYS,
  AccountDeletionService,
} from '../../src/modules/auth/account-deletion.service';
import {
  createTestApp,
  getAuthHeaders,
  jsonAuthHeaders,
  uniqueIndianMobile,
  uniqueSuffix,
} from '../helpers/app';
import { ensureAccount, issueTestSession } from '../helpers/auth-session';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';

async function count(query: ReturnType<typeof sql>): Promise<number> {
  const rows = Array.from(
    (await getDb()!.execute(query)) as ArrayLike<{ n: string }>,
  );
  return Number(rows[0]?.n ?? 0);
}

describe.skipIf(!canRunDbTests)('Account deletion integration', () => {
  let app: FastifyInstance;
  const prefix = () => `${loadAppConfig().apiPrefix}`;

  beforeAll(async () => {
    app = await createTestApp();
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'hard-deletes the account, its business data and sessions; then allows a fresh signup',
    async () => {
      const phone = uniqueIndianMobile('7');
      const accountId = await ensureAccount(phone, 'Deletion Test');
      const bootstrap = await issueTestSession(app, accountId);

      const created = await app.inject({
        method: 'POST',
        url: `${prefix()}/businesses`,
        headers: jsonAuthHeaders(bootstrap.access_token),
        payload: {
          name: `Delete Me ${uniqueSuffix()}`,
          refresh_token: bootstrap.refresh_token,
        },
      });
      expect(created.statusCode).toBeLessThan(300);
      const businessId = (created.json() as { data: { id: string } }).data.id;
      expect(businessId).toBeTruthy();
      const { access_token: token } = await issueTestSession(
        app,
        accountId,
        businessId,
      );
      // A second signed-in device (e.g. the desktop app) for the same account.
      const otherDevice = await issueTestSession(app, accountId, businessId);

      const party = await app.inject({
        method: 'POST',
        url: `${prefix()}/parties`,
        headers: jsonAuthHeaders(token),
        payload: {
          name: 'Customer To Delete',
          party_type: 'customer',
          state_code: '27',
          mobile: '9123456780',
        },
      });
      expect(party.statusCode).toBe(201);

      // A signed-in session alone cannot delete the account.
      const noOtp = await app.inject({
        method: 'DELETE',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(token),
      });
      expect(noOtp.statusCode).toBe(400);
      expect((noOtp.json() as { error: { code: string } }).error.code).toBe(
        'OTP_REQUIRED',
      );

      // A wrong OTP is refused.
      const wrongOtp = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/deletion`,
        headers: jsonAuthHeaders(token),
        payload: { review_otp: '000000' },
      });
      expect(wrongOtp.statusCode).toBe(403);

      // With the OTP (the app's mock token, accepted while dev login is on)
      // deletion is scheduled after the cooling-off period, not done now.
      const scheduled = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/deletion`,
        headers: jsonAuthHeaders(token),
        payload: { access_token: 'mock-otp-verified' },
      });
      expect(scheduled.statusCode).toBe(200);
      const scheduledAt = (
        scheduled.json() as { data: { scheduled_deletion_at: string } }
      ).data.scheduled_deletion_at;
      const daysAhead =
        (new Date(scheduledAt).getTime() - Date.now()) / (24 * 60 * 60 * 1000);
      expect(daysAhead).toBeGreaterThan(ACCOUNT_DELETION_GRACE_DAYS - 0.01);
      expect(daysAhead).toBeLessThan(ACCOUNT_DELETION_GRACE_DAYS + 0.01);
      expect(
        await count(
          sql`select count(*)::text as n from accounts where id = ${accountId}::uuid`,
        ),
      ).toBe(1);

      // Requesting deletion signs the account out everywhere: sessions from
      // before the request are refused, and so are their refresh tokens.
      const signedOut = await app.inject({
        method: 'GET',
        url: `${prefix()}/parties`,
        headers: getAuthHeaders(otherDevice.access_token),
      });
      expect(signedOut.statusCode).toBe(401);
      expect((signedOut.json() as { error: { code: string } }).error.code).toBe(
        'ACCOUNT_DELETION_PENDING',
      );
      const staleRefresh = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/refresh`,
        headers: { 'content-type': 'application/json' },
        payload: { refresh_token: otherDevice.refresh_token },
      });
      expect(staleRefresh.statusCode).toBe(401);
      expect(
        (staleRefresh.json() as { error: { code: string } }).error.code,
      ).toBe('ACCOUNT_DELETION_PENDING');

      // Signing in again works, and the session says deletion is pending ...
      const relogin = await issueTestSession(app, accountId, businessId);
      expect(relogin.account_deletion?.scheduled_deletion_at).toBe(scheduledAt);

      // ... but the account cannot be used until the deletion is cancelled.
      const locked = await app.inject({
        method: 'GET',
        url: `${prefix()}/parties`,
        headers: getAuthHeaders(relogin.access_token),
      });
      expect(locked.statusCode).toBe(403);
      expect((locked.json() as { error: { code: string } }).error.code).toBe(
        'ACCOUNT_DELETION_PENDING',
      );

      const status = await app.inject({
        method: 'GET',
        url: `${prefix()}/auth/me/deletion`,
        headers: getAuthHeaders(relogin.access_token),
      });
      expect(
        (status.json() as { data: { scheduled_deletion_at: string } }).data
          .scheduled_deletion_at,
      ).toBe(scheduledAt);

      // The new sign-in (itself OTP-verified) may cancel without another OTP.
      const cancelled = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/cancel-deletion`,
        headers: getAuthHeaders(relogin.access_token),
      });
      expect(cancelled.statusCode).toBe(200);
      expect(
        (cancelled.json() as { data: { scheduled_deletion_at: null } }).data
          .scheduled_deletion_at,
      ).toBeNull();
      const unlocked = await app.inject({
        method: 'GET',
        url: `${prefix()}/parties`,
        headers: getAuthHeaders(relogin.access_token),
      });
      expect(unlocked.statusCode).toBe(200);

      // Asking again signs that session out too; an OTP does not revive a
      // signed-out session, but a new sign-in can still cancel with one.
      await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/deletion`,
        headers: jsonAuthHeaders(relogin.access_token),
        payload: { access_token: 'mock-otp-verified' },
      });
      const cancelNoOtp = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/cancel-deletion`,
        headers: getAuthHeaders(relogin.access_token),
      });
      expect(cancelNoOtp.statusCode).toBe(401);
      const cancelledWithOtp = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/cancel-deletion`,
        headers: jsonAuthHeaders(token),
        payload: { access_token: 'mock-otp-verified' },
      });
      expect(cancelledWithOtp.statusCode).toBe(401);
      const another = await issueTestSession(app, accountId, businessId);
      const cancelOtp = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/cancel-deletion`,
        headers: jsonAuthHeaders(another.access_token),
        payload: { access_token: 'mock-otp-verified' },
      });
      expect(cancelOtp.statusCode).toBe(200);

      // Asked again, and nothing is erased before the date.
      await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/me/deletion`,
        headers: jsonAuthHeaders(another.access_token),
        payload: { access_token: 'mock-otp-verified' },
      });
      const service = new AccountDeletionService(loadAppConfig());
      await service.purgeDueDeletions(app.log);
      expect(
        await count(
          sql`select count(*)::text as n from accounts where id = ${accountId}::uuid`,
        ),
      ).toBe(1);

      // Cooling-off period over: the deletion job erases the account.
      await getDb()!.execute(
        sql`update accounts set scheduled_deletion_at = now() - interval '1 minute' where id = ${accountId}::uuid`,
      );
      expect(await service.purgeDueDeletions(app.log)).toBeGreaterThanOrEqual(
        1,
      );

      expect(
        await count(
          sql`select count(*)::text as n from accounts where id = ${accountId}::uuid`,
        ),
      ).toBe(0);
      expect(
        await count(
          sql`select count(*)::text as n from businesses where id = ${businessId}::uuid`,
        ),
      ).toBe(0);
      expect(
        await count(
          sql`select count(*)::text as n from parties where business_id = ${businessId}::uuid`,
        ),
      ).toBe(0);
      expect(
        await count(
          sql`select count(*)::text as n from users where account_id = ${accountId}::uuid`,
        ),
      ).toBe(0);
      expect(
        await count(
          sql`select count(*)::text as n from refresh_tokens where account_id = ${accountId}::uuid`,
        ),
      ).toBe(0);

      // The old access token no longer resolves to an account.
      const again = await app.inject({
        method: 'DELETE',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(token),
      });
      expect(again.statusCode).toBe(401);
      expect((again.json() as { error: { code: string } }).error.code).toBe(
        'ACCOUNT_DELETED',
      );

      // The other device is told the account was deleted: its still-valid
      // access token is refused straight away ...
      const otherDeviceCall = await app.inject({
        method: 'GET',
        url: `${prefix()}/parties`,
        headers: getAuthHeaders(otherDevice.access_token),
      });
      expect(otherDeviceCall.statusCode).toBe(401);
      expect(
        (otherDeviceCall.json() as { error: { code: string } }).error.code,
      ).toBe('ACCOUNT_DELETED');

      // ... and so is a refresh token the deletion request signed out.
      const otherDeviceRefresh = await app.inject({
        method: 'POST',
        url: `${prefix()}/auth/refresh`,
        headers: { 'content-type': 'application/json' },
        payload: { refresh_token: another.refresh_token },
      });
      expect(otherDeviceRefresh.statusCode).toBe(401);
      expect(
        (otherDeviceRefresh.json() as { error: { code: string } }).error.code,
      ).toBe('ACCOUNT_DELETED');

      // Only token hashes are kept, and nothing ties them to the account.
      expect(
        await count(
          sql`select count(*)::text as n from deleted_account_sessions`,
        ),
      ).toBeGreaterThan(0);

      // Signing up again with the same phone yields a brand-new, empty account.
      const newAccountId = await ensureAccount(phone, 'Deletion Test');
      expect(newAccountId).not.toBe(accountId);
      const fresh = await issueTestSession(app, newAccountId);
      const freshMe = await app.inject({
        method: 'GET',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(fresh.access_token),
      });
      expect(freshMe.statusCode).toBe(200);
      expect(
        (freshMe.json() as { data: { businesses: unknown[] } }).data.businesses,
      ).toHaveLength(0);

      // Clean up the fresh account.
      await getDb()!.execute(
        sql`update accounts set scheduled_deletion_at = now() where id = ${newAccountId}::uuid`,
      );
      await service.purgeDueDeletions(app.log);
    },
    INTEGRATION_TIMEOUT_MS * 3,
  );
});
