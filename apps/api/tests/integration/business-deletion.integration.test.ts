import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
import { BusinessRepository } from '../../src/modules/business/business.repository';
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

const businessCount = (id: string) =>
  count(sql`select count(*)::text as n from businesses where id = ${id}::uuid`);

/** Moves the deletion date into the past, as if the 30 days had elapsed. */
const makeDue = (id: string) =>
  getDb()!.execute(sql`
    update businesses
    set scheduled_deletion_at = now() - interval '1 minute', updated_at = now()
    where id = ${id}::uuid
  `);

describe.skipIf(!canRunDbTests)('Company deletion integration', () => {
  let app: FastifyInstance;
  const prefix = () => `${loadAppConfig().apiPrefix}`;

  beforeAll(async () => {
    app = await createTestApp();
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'erases a company only once its grace period ends and it was not restored',
    async () => {
      const accountId = await ensureAccount(
        uniqueIndianMobile('7'),
        'Company Deletion Test',
      );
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

      const requestDeletion = () =>
        app.inject({
          method: 'DELETE',
          url: `${prefix()}/businesses/${businessId}`,
          headers: getAuthHeaders(token),
        });
      const repository = new BusinessRepository(getDb()!);

      // Within the grace period nothing happens.
      expect((await requestDeletion()).statusCode).toBe(204);
      expect(await repository.findDueDeletionIds()).not.toContain(businessId);
      expect(await repository.purgeIfDue(businessId)).toBeNull();

      // A restored company is never erased.
      const restored = await app.inject({
        method: 'POST',
        url: `${prefix()}/businesses/${businessId}/cancel-deletion`,
        headers: getAuthHeaders(token),
      });
      expect(restored.statusCode).toBe(204);
      expect(await repository.purgeIfDue(businessId)).toBeNull();
      expect(await businessCount(businessId)).toBe(1);

      // Due: erased, even though the row changed after the request.
      expect((await requestDeletion()).statusCode).toBe(204);
      await makeDue(businessId);
      expect(await repository.findDueDeletionIds()).toContain(businessId);
      expect(await repository.purgeIfDue(businessId)).not.toBeNull();

      expect(await businessCount(businessId)).toBe(0);
      for (const table of ['parties', 'users']) {
        expect(
          await count(
            sql`select count(*)::text as n from ${sql.identifier(table)} where business_id = ${businessId}::uuid`,
          ),
        ).toBe(0);
      }
      // The owner keeps their account.
      expect(
        await count(
          sql`select count(*)::text as n from accounts where id = ${accountId}::uuid`,
        ),
      ).toBe(1);

      await app.inject({
        method: 'DELETE',
        url: `${prefix()}/auth/me`,
        headers: getAuthHeaders(token),
      });
    },
    INTEGRATION_TIMEOUT_MS * 3,
  );
});
