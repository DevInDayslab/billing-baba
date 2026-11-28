import 'dotenv/config';
import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { FastifyInstance } from 'fastify';
import {
  applyIntegrationTestEnv,
  signPartnerRequest,
} from '../helpers/integration-hmac';
import { createTestApp } from '../helpers/app';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';
import { createInventoryFixtures } from '../helpers/fixtures';
import { connectNazdikwalaForTests } from '../helpers/nazdikwala-integration-setup';
import { uniqueSuffix } from '../helpers/app';

describe.skipIf(!canRunDbTests)('Nazdikwala inbound webhooks', () => {
  let app: FastifyInstance;
  let link: Awaited<ReturnType<typeof connectNazdikwalaForTests>>;
  let itemId: string;
  let unitShortName: string;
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
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'POST orders upserts online order and dedupes on event_id',
    async () => {
      const externalOrderId = crypto.randomUUID();
      const eventId = crypto.randomUUID();
      const payload = {
        schema_version: 1,
        event_id: eventId,
        event_type: 'sync.order.marketplace_created',
        integration_id: link.integrationId,
        data: {
          external_order_id: externalOrderId,
          bb_online_order_status: 'pending',
          order_payload: {
            nazdikwala_order_id: externalOrderId,
            totals: { total_minor: 15000 },
            lines: [],
          },
        },
      };
      const signed = signPartnerRequest(
        link.partnerSecret,
        link.integrationId,
        payload,
      );
      const first = await app.inject({
        method: 'POST',
        url: `${link.webhooksPrefix}/orders`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(first.statusCode).toBe(202);
      const firstBody = first.json() as { online_order_id: string };
      expect(firstBody.accepted).toBe(true);
      expect(firstBody.online_order_id).toBeTruthy();

      const dupSigned = signPartnerRequest(
        link.partnerSecret,
        link.integrationId,
        payload,
        crypto.randomUUID(),
      );
      const second = await app.inject({
        method: 'POST',
        url: `${link.webhooksPrefix}/orders`,
        headers: dupSigned.headers,
        payload: dupSigned.payload,
      });
      expect(second.statusCode).toBe(200);
      const secondBody = second.json() as {
        online_order_id: string;
        duplicate?: boolean;
      };
      expect(secondBody.online_order_id).toBe(firstBody.online_order_id);
      expect(secondBody.duplicate).toBe(true);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'POST movement returns UNIT_NOT_MAPPED for unknown unit',
    async () => {
      const payload = {
        schema_version: 1,
        event_id: crypto.randomUUID(),
        event_type: 'sync.inventory.movement_intent_requested',
        integration_id: link.integrationId,
        data: {
          movement_intent_id: crypto.randomUUID(),
          billing_baba_item_id: itemId,
          unit_name: `nope-${suffix}`,
          quantity: '1',
        },
      };
      const signed = signPartnerRequest(
        link.partnerSecret,
        link.integrationId,
        payload,
      );
      const res = await app.inject({
        method: 'POST',
        url: `${link.webhooksPrefix}/movement`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(res.statusCode).toBe(422);
      const body = res.json() as { error?: { code?: string } };
      expect(body.error?.code).toBe('UNIT_NOT_MAPPED');
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'POST movement applies stock when unit matches base unit',
    async () => {
      const payload = {
        schema_version: 1,
        event_id: crypto.randomUUID(),
        event_type: 'sync.inventory.movement_intent_requested',
        integration_id: link.integrationId,
        data: {
          movement_intent_id: crypto.randomUUID(),
          billing_baba_item_id: itemId,
          unit_name: unitShortName,
          quantity: '1',
        },
      };
      const signed = signPartnerRequest(
        link.partnerSecret,
        link.integrationId,
        payload,
      );
      const res = await app.inject({
        method: 'POST',
        url: `${link.webhooksPrefix}/movement`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(res.statusCode).toBe(202);
      expect(res.json()).toEqual({ accepted: true });
    },
    INTEGRATION_TIMEOUT_MS,
  );
});
