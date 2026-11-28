import 'dotenv/config';
import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { FastifyInstance } from 'fastify';
import { and, eq } from 'drizzle-orm';
import { loadAppConfig } from '../../src/config/app_config';
import { getDb } from '../../src/db/client';
import { salesDocuments } from '../../src/db/schema/sales/tables';
import {
  applyIntegrationTestEnv,
  signPartnerRequest,
} from '../helpers/integration-hmac';
import { createTestApp, jsonAuthHeaders, uniqueSuffix } from '../helpers/app';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';
import { createInventoryFixtures } from '../helpers/fixtures';
import { connectNazdikwalaForTests } from '../helpers/nazdikwala-integration-setup';

describe.skipIf(!canRunDbTests)('Nazdikwala online order operator APIs', () => {
  let app: FastifyInstance;
  let link: Awaited<ReturnType<typeof connectNazdikwalaForTests>>;
  let itemId: string;
  let unitShortName: string;
  let onlineOrderId: string;
  const suffix = uniqueSuffix();

  beforeAll(async () => {
    const secrets = applyIntegrationTestEnv();
    app = await createTestApp();
    link = await connectNazdikwalaForTests(app, secrets.platformSecret);
    const fixtures = await createInventoryFixtures(
      app,
      link.ownerToken,
      suffix,
    );
    itemId = fixtures.itemId;
    unitShortName = fixtures.unitShortName;

    const externalOrderId = crypto.randomUUID();
    const lineId = crypto.randomUUID();
    const orderPayload = {
      schema_version: 1,
      nazdikwala_order_id: externalOrderId,
      order_number: `NW-${suffix}`,
      totals: { total_minor: 15000 },
      lines: [
        {
          line_id: lineId,
          quantity: '1',
          unit_name: unitShortName,
          unit_price_minor: 15000,
          mapping_status: 'ACTIVE',
          billing_baba_item_id: itemId,
        },
      ],
    };
    const webhookBody = {
      schema_version: 1,
      event_id: crypto.randomUUID(),
      event_type: 'sync.order.marketplace_created',
      integration_id: link.integrationId,
      data: {
        external_order_id: externalOrderId,
        bb_online_order_status: 'pending',
        order_payload: orderPayload,
      },
    };
    const signed = signPartnerRequest(
      link.partnerSecret,
      link.integrationId,
      webhookBody,
    );
    const ingested = await app.inject({
      method: 'POST',
      url: `${link.webhooksPrefix}/orders`,
      headers: signed.headers,
      payload: signed.payload,
    });
    expect(ingested.statusCode).toBe(202);
    onlineOrderId = (ingested.json() as { online_order_id: string })
      .online_order_id;
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'accept → finalize creates finalized sales document',
    async () => {
      const accept = await app.inject({
        method: 'PATCH',
        url: `${link.integrationPrefix}/online-orders/${onlineOrderId}`,
        headers: jsonAuthHeaders(link.ownerToken),
        payload: { status: 'accepted' },
      });
      expect(accept.statusCode).toBe(200);
      expect((accept.json() as { data: { status: string } }).data.status).toBe(
        'accepted',
      );

      const finalize = await app.inject({
        method: 'PATCH',
        url: `${link.integrationPrefix}/online-orders/${onlineOrderId}`,
        headers: jsonAuthHeaders(link.ownerToken),
        payload: { finalize: true },
      });
      expect(finalize.statusCode).toBe(200);
      const finalizeBody = finalize.json() as {
        data: {
          status: string;
          sales_document_id: string;
          document_number: string;
        };
      };
      expect(finalizeBody.data.status).toBe('completed');
      expect(finalizeBody.data.sales_document_id).toBeTruthy();
      expect(finalizeBody.data.document_number).toBeTruthy();

      const db = getDb();
      expect(db).toBeTruthy();
      const [doc] = await db!
        .select({
          status: salesDocuments.status,
          documentNumber: salesDocuments.documentNumber,
        })
        .from(salesDocuments)
        .where(
          and(
            eq(salesDocuments.id, finalizeBody.data.sales_document_id),
            eq(salesDocuments.businessId, link.businessId),
          ),
        )
        .limit(1);
      expect(doc?.status).toBe('finalized');
      expect(doc?.documentNumber).toBe(finalizeBody.data.document_number);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'list online orders returns ingested order',
    async () => {
      const config = loadAppConfig();
      expect(config.integration).not.toBeNull();
      const list = await app.inject({
        method: 'GET',
        url: `${link.integrationPrefix}/online-orders?status=completed`,
        headers: jsonAuthHeaders(link.ownerToken),
      });
      expect(list.statusCode).toBe(200);
      const rows = (list.json() as { data: { data: Array<{ id: string }> } })
        .data.data;
      expect(rows.some((row) => row.id === onlineOrderId)).toBe(true);
    },
    INTEGRATION_TIMEOUT_MS,
  );
});
