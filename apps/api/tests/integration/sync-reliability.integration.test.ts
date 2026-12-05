import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { randomUUID } from 'node:crypto';
import { sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
import { encodeCursor } from '../../src/modules/sync/cursor';
import { ZERO_UUID } from '../../src/modules/sync/sync.constants';
import {
  createTestApp,
  jsonAuthHeaders,
  login,
  uniqueSuffix,
} from '../helpers/app';
import { canRunDbTests } from '../helpers/env';

type Change = { entity_id: string; payload: Record<string, unknown> | null };
type PullPage = { changes: Change[]; next_cursor: string; has_more: boolean };
type PushResult = {
  accepted: { mutation_id: string }[];
  conflicts: { mutation_id: string }[];
  errors: { mutation_id: string; code: string; message: string }[];
};

describe.skipIf(!canRunDbTests)('Sync reliability integration', () => {
  let app: FastifyInstance;
  let headers: Record<string, string>;
  let prefix: string;
  let businessId: string;
  const deviceId = randomUUID();
  const suffix = uniqueSuffix();

  beforeAll(async () => {
    app = await createTestApp();
    const token = await login(app);
    businessId = JSON.parse(
      Buffer.from(token.split('.')[1]!, 'base64url').toString(),
    ).business_id;
    headers = {
      ...jsonAuthHeaders(token),
      'x-device-id': deviceId,
      'x-app-version': '1.4.0',
      'x-sync-protocol-version': '1',
    };
    prefix = `${loadAppConfig().apiPrefix}/sync`;
    const registered = await app.inject({
      method: 'POST',
      url: `${prefix}/devices`,
      headers,
      payload: {
        device_id: deviceId,
        platform: 'macos',
        app_version: '1.4.0',
        device_name: `reliability-${suffix}`,
      },
    });
    expect(registered.statusCode).toBe(200);
  });

  afterAll(async () => {
    await app.close();
  });

  async function pull(cursor: string, limit = 500): Promise<PullPage> {
    const response = await app.inject({
      method: 'GET',
      url: `${prefix}/pull?cursor=${cursor}&limit=${limit}&entity_types=categories`,
      headers,
    });
    expect(response.statusCode).toBe(200);
    return (response.json() as { data: PullPage }).data;
  }

  const cursorAt = (date: Date) =>
    encodeCursor({ t: date.toISOString(), i: ZERO_UUID });

  function mutation(
    entityType: string,
    payload: Record<string, unknown>,
    overrides: Record<string, unknown> = {},
  ) {
    return {
      mutation_id: randomUUID(),
      kind: 'row',
      entity_type: entityType,
      entity_id: randomUUID(),
      operation: 'create',
      base_sync_version: 0,
      payload,
      client_updated_at: new Date().toISOString(),
      ...overrides,
    };
  }

  async function push(mutations: unknown[]): Promise<PushResult> {
    const response = await app.inject({
      method: 'POST',
      url: `${prefix}/push`,
      headers,
      payload: {
        device_id: deviceId,
        client_batch_id: randomUUID(),
        mutations,
      },
    });
    expect(response.statusCode).toBe(200);
    return (response.json() as { data: PushResult }).data;
  }

  /** Writes a row the way a slow transaction would: stamped in the past. */
  async function insertCategory(name: string, updatedAt: string) {
    const id = randomUUID();
    await getDb()!.execute(
      sql`insert into categories (id, business_id, name, updated_at)
          values (${id}, ${businessId}, ${name}, ${updatedAt}::timestamptz)`,
    );
    return id;
  }

  test('a row that commits late is still delivered', async () => {
    const start = cursorAt(new Date(Date.now() - 1_000));
    const first = await push([
      mutation('categories', { name: `Early ${suffix}` }),
    ]);
    expect(first.accepted).toHaveLength(1);
    const earlyId = (first.accepted[0] as unknown as { entity_id: string })
      .entity_id;
    const page = await pull(start);
    expect(page.changes.map((change) => change.entity_id)).toContain(earlyId);

    // Stamped before the row above, visible only after the first pull.
    const lateId = await insertCategory(
      `Late ${suffix}`,
      new Date(Date.now() - 500).toISOString(),
    );
    const again = await pull(page.next_cursor);
    expect(again.changes.map((change) => change.entity_id)).toContain(lateId);
  });

  test('an empty pull keeps the cursor', async () => {
    const cursor = cursorAt(new Date(Date.now() + 60_000));
    const page = await pull(cursor);
    expect(page.changes).toEqual([]);
    expect(page.next_cursor).toBe(cursor);
  });

  test('microsecond timestamps page through exactly once', async () => {
    // Same millisecond, different microseconds: the cursor only carries ms.
    const base = '2001-02-03T04:05:06.789';
    const expected: string[] = [];
    for (let i = 0; i < 7; i++) {
      expected.push(
        await insertCategory(`Micro ${suffix} ${i}`, `${base}${9 - i}00Z`),
      );
    }
    const seen: string[] = [];
    let cursor = cursorAt(new Date('2001-02-03T00:00:00.000Z'));
    for (let page = 0; page < 20; page++) {
      const result = await pull(cursor, 2);
      seen.push(...result.changes.map((change) => change.entity_id));
      cursor = result.next_cursor;
      if (expected.every((id) => seen.includes(id)) || !result.has_more) break;
    }
    const ours = seen.filter((id) => expected.includes(id));
    expect(ours.sort()).toEqual(expected.sort());
  });

  test('one duplicate is reported plainly and the rest still saves', async () => {
    const mobile = `9${Date.now().toString().slice(-9)}`;
    const party = (name: string, phone: string) =>
      mutation('parties', { name, mobile: phone, party_type: 'customer' });
    await push([party(`One ${suffix}`, mobile)]);

    const duplicate = party(`Two ${suffix}`, mobile);
    const fine = mutation('categories', { name: `Fine ${suffix}` });
    const result = await push([duplicate, fine]);

    expect(result.accepted.map((r) => r.mutation_id)).toEqual([
      fine.mutation_id,
    ]);
    expect(result.errors).toHaveLength(1);
    expect(result.errors[0]!.code).toBe('DUPLICATE');
    expect(result.errors[0]!.message).toContain('mobile number');
    expect(result.errors[0]!.message.toLowerCase()).not.toContain('insert');
  });

  test('an update that creates a duplicate does not fail the batch', async () => {
    const taken = `8${Date.now().toString().slice(-9)}`;
    const first = mutation('parties', {
      name: `Taken ${suffix}`,
      mobile: taken,
      party_type: 'customer',
    });
    const second = mutation('parties', {
      name: `Other ${suffix}`,
      party_type: 'customer',
    });
    await push([first, second]);

    const result = await push([
      mutation(
        'parties',
        { mobile: taken },
        {
          entity_id: second.entity_id,
          operation: 'update',
          base_sync_version: 1,
        },
      ),
    ]);
    expect(result.errors[0]?.code).toBe('DUPLICATE');
  });

  test('a second draft with the same number is saved without it', async () => {
    const draft = () =>
      mutation('sales_documents', {
        document_type: 'tax_invoice',
        status: 'draft',
        document_series: 'INV',
        document_number: `DUP-${suffix}`,
        document_date: new Date().toISOString(),
        subtotal: '1',
        discount_total: '0',
        tax_amount: '0',
        total_amount: '1',
      });
    const first = draft();
    const second = draft();
    const result = await push([first, second]);
    expect(result.errors).toEqual([]);
    expect(result.accepted).toHaveLength(2);
  });

  test('deleting a row the server never received succeeds', async () => {
    const result = await push([
      mutation('categories', {}, { operation: 'delete' }),
    ]);
    expect(result.errors).toEqual([]);
    expect(result.accepted).toHaveLength(1);
  });

  test('two writers on one version: exactly one wins', async () => {
    const created = mutation('categories', { name: `Race ${suffix}` });
    await push([created]);
    const edit = (name: string) =>
      push([
        mutation(
          'categories',
          { name },
          {
            entity_id: created.entity_id,
            operation: 'update',
            base_sync_version: 1,
          },
        ),
      ]);
    const results = await Promise.all([
      edit(`Race A ${suffix}`),
      edit(`Race B ${suffix}`),
    ]);
    expect(results.flatMap((r) => r.accepted)).toHaveLength(1);
    expect(results.flatMap((r) => r.conflicts)).toHaveLength(1);
  });
});
