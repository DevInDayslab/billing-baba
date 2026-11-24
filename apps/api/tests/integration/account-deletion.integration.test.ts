import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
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

      const deleted = await app.inject({
        method: 'DELETE',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(token),
      });
      expect(deleted.statusCode).toBe(200);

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
      expect([401, 404]).toContain(again.statusCode);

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

      await app.inject({
        method: 'DELETE',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(fresh.access_token),
      });
    },
    INTEGRATION_TIMEOUT_MS * 3,
  );
});
