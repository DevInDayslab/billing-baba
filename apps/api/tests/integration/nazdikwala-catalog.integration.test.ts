import 'dotenv/config';
import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import {
  applyIntegrationTestEnv,
  signPartnerRequest,
  signPlatformRequest,
} from '../helpers/integration-hmac';
import { createTestApp, jsonAuthHeaders, login } from '../helpers/app';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';

describe.skipIf(!canRunDbTests)('Nazdikwala catalog integration', () => {
  let app: FastifyInstance;
  let ownerToken: string;
  let businessId: string;
  let platformSecret: string;
  let prefix: string;
  let partnerSecret: string;
  let integrationId: string;

  beforeAll(async () => {
    const secrets = applyIntegrationTestEnv();
    platformSecret = secrets.platformSecret;
    app = await createTestApp();
    ownerToken = await login(app);
    const config = loadAppConfig();
    prefix = `${config.apiPrefix}/integrations/nazdikwala`;

    const me = await app.inject({
      method: 'GET',
      url: `${config.apiPrefix}/auth/me`,
      headers: jsonAuthHeaders(ownerToken),
    });
    const resolvedBusinessId = (
      me.json() as { data: { businesses: Array<{ id: string }> } }
    ).data.businesses[0]?.id;
    if (!resolvedBusinessId) {
      throw new Error('Test user has no business');
    }
    businessId = resolvedBusinessId;

    const initiate = await app.inject({
      method: 'POST',
      url: `${prefix}/link/initiate`,
      headers: jsonAuthHeaders(ownerToken),
      payload: {
        schema_version: 1,
        business_id: businessId,
        idempotency_key: crypto.randomUUID(),
      },
    });
    const challenge = initiate.json() as {
      data: { link_challenge_id: string; challenge_code: string };
    };
    const vendorId = crypto.randomUUID();
    const authPayload = {
      schema_version: 1,
      link_challenge_id: challenge.data.link_challenge_id,
      challenge_code: challenge.data.challenge_code,
      nazdikwala_vendor_id: vendorId,
      idempotency_key: crypto.randomUUID(),
    };
    const authSigned = signPlatformRequest(platformSecret, authPayload);
    const authRes = await app.inject({
      method: 'POST',
      url: `${prefix}/link/authorize`,
      headers: authSigned.headers,
      payload: authSigned.payload,
    });
    const authBody = authRes.json() as {
      integration_id: string;
      authorization_code: string;
    };
    integrationId = authBody.integration_id;
    partnerSecret = `test-partner-${integrationId}`;
    const completePayload = {
      schema_version: 1,
      authorization_code: authBody.authorization_code,
      nazdikwala_vendor_id: vendorId,
      integration_id: integrationId,
      idempotency_key: crypto.randomUUID(),
      nazdikwala_partner_secret: `nw-out-${integrationId}`,
    };
    const completeSigned = signPlatformRequest(platformSecret, completePayload);
    const completeRes = await app.inject({
      method: 'POST',
      url: `${prefix}/link/complete`,
      headers: completeSigned.headers,
      payload: completeSigned.payload,
    });
    const completeJson = completeRes.json() as { partner_secret?: string };
    partnerSecret = completeJson.partner_secret ?? partnerSecret;
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'GET catalog/items with partner HMAC returns paginated items',
    async () => {
      const config = loadAppConfig();
      const signed = signPartnerRequest(partnerSecret, integrationId, '');
      const res = await app.inject({
        method: 'GET',
        url: `${prefix}/catalog/items?limit=10`,
        headers: signed.headers,
      });
      expect(res.statusCode).toBe(200);
      const body = res.json() as {
        data: unknown[];
        next_cursor: string | null;
      };
      expect(Array.isArray(body.data)).toBe(true);
      expect(config.integration).not.toBeNull();
    },
    INTEGRATION_TIMEOUT_MS,
  );
});
