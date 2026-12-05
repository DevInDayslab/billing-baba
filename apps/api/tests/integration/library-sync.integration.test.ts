import 'dotenv/config';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import { randomUUID } from 'node:crypto';
import { eq, sql } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
import {
  libraryItemSync,
  libraryItems,
} from '../../src/db/schema/inventory/library.table';
import type { LibraryEnricher } from '../../src/modules/inventory/library-enrichment.gemini';
import { LibrarySyncService } from '../../src/modules/inventory/library-sync.service';
import {
  createTestApp,
  jsonAuthHeaders,
  login,
  uniqueSuffix,
} from '../helpers/app';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';

describe.skipIf(!canRunDbTests)('Master library vendor sync', () => {
  let app: FastifyInstance;
  let token: string;
  let apiPrefix: string;
  let unit: string;
  const tag = `Z${uniqueSuffix()}`;

  const asked: string[] = [];
  let geminiDown = false;
  const enricher: LibraryEnricher = {
    async enrich(products) {
      if (geminiDown) throw new Error('Gemini unavailable');
      return new Map(
        products.map((product) => {
          asked.push(product.name);
          return [
            product.ref,
            {
              isProduct: !product.name.includes('JUNK'),
              industry: 'Grocery',
              category: `Pet Food ${tag}`,
            },
          ];
        }),
      );
    },
    async fillMissing(products) {
      return new Map(
        products.map((product) => [
          product.ref,
          { brand: 'Fena', mrp: 80, hsnCode: '3402', taxRate: 18 },
        ]),
      );
    },
  };

  const db = () => getDb()!;
  const drain = async (service: LibrarySyncService) => {
    for (let i = 0; i < 500; i++) {
      const batch = await service.processBatch();
      if (batch.claimed === 0 || batch.geminiFailed) return;
    }
  };
  const post = (path: string, payload: object) =>
    app.inject({
      method: 'POST',
      url: `${apiPrefix}${path}`,
      headers: jsonAuthHeaders(token),
      payload,
    });
  const createItem = async (name: string, extra: object = {}) => {
    const response = await post('/inventory/items', {
      name,
      item_type: 'product',
      base_unit: unit,
      sale_price: '70',
      ...extra,
    });
    expect(response.statusCode).toBe(201);
    return (response.json() as { data: { id: string } }).data.id;
  };
  const syncRow = async (itemId: string) => {
    const [row] = await db()
      .select()
      .from(libraryItemSync)
      .where(eq(libraryItemSync.itemId, itemId));
    return row;
  };
  const libraryRows = (name: string) =>
    db()
      .select()
      .from(libraryItems)
      .where(
        sql`library_name_key(${libraryItems.name}) = library_name_key(${name})`,
      );

  beforeAll(async () => {
    app = await createTestApp();
    token = await login(app);
    apiPrefix = loadAppConfig().apiPrefix;
    const unitResponse = await post('/inventory/units', {
      name: `Unit ${tag}`,
      short_name: tag,
    });
    expect(unitResponse.statusCode).toBe(201);
    unit = (unitResponse.json() as { data: { short_name: string } }).data
      .short_name;
    // Clear anything other tests left unprocessed.
    await drain(new LibrarySyncService(db(), enricher));
  }, INTEGRATION_TIMEOUT_MS * 2);

  afterAll(async () => {
    await app.close();
  });

  test(
    'adds new products once and leaves out the rest',
    async () => {
      const category = await post('/inventory/categories', {
        name: 'Detergents and Washing Soaps',
      });
      const categoryId = (category.json() as { data?: { id: string } }).data
        ?.id;
      expect(categoryId).toBeDefined();

      const name = `Fina Detergent 1kg ${tag}`;
      const added = await createItem(name, {
        category_id: categoryId,
        mrp: '95',
      });
      const seeded = await createItem('Surf Excel Easy Wash 1.5kg');
      const service = await createItem(`Delivery ${tag}`, {
        item_type: 'service',
        has_stock_tracking: false,
      });
      const junk = await createItem(`Junk ${tag}`);

      asked.length = 0;
      await drain(new LibrarySyncService(db(), enricher));

      const rows = await libraryRows(name);
      expect(rows).toHaveLength(1);
      expect(rows[0]).toMatchObject({
        industry: 'Personal Care and Home',
        category: 'Detergents and Washing Soaps',
        brand: 'Fena',
        mrp: '95.0000',
        salePrice: '95.0000',
        hsnCode: '3402',
        taxRate: '18.0000',
        source: 'vendor',
        isActive: true,
      });
      expect(await syncRow(added)).toMatchObject({
        status: 'added',
        libraryItemId: rows[0]!.id,
      });
      expect((await syncRow(seeded))?.status).toBe('duplicate');
      expect(await libraryRows('Surf Excel Easy Wash 1.5kg')).toHaveLength(1);
      expect((await syncRow(junk))?.status).toBe('skipped');
      expect(await libraryRows(`Junk ${tag}`)).toHaveLength(0);
      expect(await syncRow(service)).toBeUndefined();
      expect(asked.some((entry) => entry.includes('SURF EXCEL'))).toBe(false);

      const listed = await app.inject({
        method: 'GET',
        url: `${apiPrefix}/inventory/library/items?search=${tag}`,
        headers: jsonAuthHeaders(token),
      });
      expect(
        (listed.json() as { data: unknown[] }).data.length,
      ).toBeGreaterThan(0);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'picks up offline-synced items and matches near-identical names',
    async () => {
      const deviceId = randomUUID();
      const headers = {
        ...jsonAuthHeaders(token),
        'x-device-id': deviceId,
        'x-app-version': '1.4.0',
        'x-sync-protocol-version': '1',
      };
      await app.inject({
        method: 'POST',
        url: `${apiPrefix}/sync/devices`,
        headers,
        payload: {
          device_id: deviceId,
          platform: 'macos',
          app_version: '1.4.0',
          device_name: `library-${tag}`,
        },
      });

      const first = randomUUID();
      const second = randomUUID();
      const mutation = (id: string, name: string) => ({
        mutation_id: randomUUID(),
        kind: 'row',
        entity_type: 'items',
        entity_id: id,
        operation: 'create',
        base_sync_version: 0,
        payload: {
          name,
          item_type: 'product',
          base_unit: unit,
          sale_price: '10',
          purchase_price: '0',
        },
        client_updated_at: new Date().toISOString(),
      });
      const pushed = await app.inject({
        method: 'POST',
        url: `${apiPrefix}/sync/push`,
        headers,
        payload: {
          device_id: deviceId,
          client_batch_id: randomUUID(),
          mutations: [
            mutation(first, `Zorbo Dog Biscuit 200g ${tag}`),
            mutation(second, `zorbo dog-biscuit 200 g ${tag}`),
          ],
        },
      });
      expect(pushed.statusCode).toBe(200);

      await drain(new LibrarySyncService(db(), enricher));

      const rows = await libraryRows(`Zorbo Dog Biscuit 200g ${tag}`);
      expect(rows).toHaveLength(1);
      expect(rows[0]).toMatchObject({
        industry: 'Grocery',
        category: `Pet Food ${tag}`,
        salePrice: '80.0000',
      });
      const statuses = [
        (await syncRow(first))?.status,
        (await syncRow(second))?.status,
      ].sort();
      expect(statuses).toEqual(['added', 'duplicate']);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'retries after a Gemini outage and gives up after five attempts',
    async () => {
      const service = new LibrarySyncService(db(), enricher);
      const recovers = await createItem(`Retry Soap ${tag}`);
      geminiDown = true;
      expect(await service.processBatch()).toEqual({
        claimed: 1,
        geminiFailed: true,
      });
      expect(await syncRow(recovers)).toMatchObject({
        status: 'pending',
        attempts: 1,
        lastError: 'Gemini unavailable',
      });
      // Not due yet.
      expect((await service.processBatch()).claimed).toBe(0);
      expect((await service.nextRetryAt())!.getTime()).toBeGreaterThan(
        Date.now(),
      );

      const makeDue = (itemId: string, attempts?: number) =>
        db()
          .update(libraryItemSync)
          .set({ nextAttemptAt: new Date(0), attempts })
          .where(eq(libraryItemSync.itemId, itemId));

      geminiDown = false;
      await makeDue(recovers);
      await service.processBatch();
      expect((await syncRow(recovers))?.status).toBe('added');

      const gaveUp = await createItem(`Failing Soap ${tag}`);
      geminiDown = true;
      await service.processBatch();
      await makeDue(gaveUp, 4);
      await service.processBatch();
      expect(await syncRow(gaveUp)).toMatchObject({
        status: 'failed',
        attempts: 5,
      });
      expect(await service.nextRetryAt()).toBeNull();
      geminiDown = false;
    },
    INTEGRATION_TIMEOUT_MS,
  );
});
