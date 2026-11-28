import 'dotenv/config';
import crypto from 'node:crypto';
import { afterAll, beforeAll, describe, expect, test } from 'bun:test';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { resetIntegrationRateLimitsForTests } from '../../src/modules/integrations/shared/integration-rate-limit.service';
import {
  applyIntegrationTestEnv,
  signPartnerRequest,
  signPlatformRequest,
} from '../helpers/integration-hmac';
import { getDb } from '../../src/db/client';
import { integrationPlatformSecrets } from '../../src/db/schema/integrations/tables';
import { createTestApp, jsonAuthHeaders, login } from '../helpers/app';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';

describe.skipIf(!canRunDbTests)('Nazdikwala integration auth', () => {
  let app: FastifyInstance;
  let ownerToken: string;
  let businessId: string;
  let platformSecret: string;
  let prefix: string;

  const vendorId = crypto.randomUUID();

  async function disconnectIfConnected(): Promise<void> {
    const status = await app.inject({
      method: 'GET',
      url: `${prefix}/status`,
      headers: jsonAuthHeaders(ownerToken),
    });
    if (status.statusCode !== 200) {
      return;
    }
    const body = status.json() as { data: { connected: boolean } };
    if (!body.data.connected) {
      return;
    }
    await app.inject({
      method: 'POST',
      url: `${prefix}/disconnect`,
      headers: jsonAuthHeaders(ownerToken),
      payload: {
        schema_version: 1,
        idempotency_key: crypto.randomUUID(),
      },
    });
  }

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
    const meBody = me.json() as {
      data: { businesses: Array<{ id: string }> };
    };
    businessId = meBody.data.businesses[0]?.id ?? '';
    expect(businessId).toBeTruthy();

    const db = getDb();
    if (db) {
      await db.delete(integrationPlatformSecrets);
    }
  });

  afterAll(async () => {
    await app.close();
  });

  test(
    'happy path: initiate, authorize, complete, partner ping',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const idem = crypto.randomUUID();

      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: idem,
        },
      });
      expect(initiated.statusCode).toBe(200);
      const initBody = initiated.json() as {
        data: {
          link_challenge_id: string;
          challenge_code: string;
          integration_id: string;
        };
      };

      const authorizePayload = {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendorId,
        idempotency_key: crypto.randomUUID(),
      };
      const signedAuthorize = signPlatformRequest(
        platformSecret,
        authorizePayload,
      );
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      expect(authorized.statusCode).toBe(200);
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };

      const completePayload = {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendorId,
        integration_id: authBody.integration_id,
        idempotency_key: crypto.randomUUID(),
      };
      const signedComplete = signPlatformRequest(
        platformSecret,
        completePayload,
      );
      const completed = await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });
      expect(completed.statusCode).toBe(200);
      const completeBody = completed.json() as {
        partner_secret: string;
        integration_id: string;
      };
      expect(completeBody.partner_secret).toBeTruthy();

      const signedPing = signPartnerRequest(
        completeBody.partner_secret,
        completeBody.integration_id,
        {},
      );
      const ping = await app.inject({
        method: 'POST',
        url: `${prefix}/partner/ping`,
        headers: signedPing.headers,
        payload: signedPing.payload,
      });
      expect(ping.statusCode).toBe(200);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'complete idempotent replay does not return partner_secret',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const idemInit = crypto.randomUUID();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: idemInit,
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const vendor = crypto.randomUUID();
      const authorizePayload = {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      };
      const signedAuthorize = signPlatformRequest(
        platformSecret,
        authorizePayload,
      );
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };

      const completeKey = crypto.randomUUID();
      const completePayload = {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendor,
        integration_id: authBody.integration_id,
        idempotency_key: completeKey,
      };
      const signedComplete = signPlatformRequest(
        platformSecret,
        completePayload,
      );
      await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });

      const replay = await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });
      expect(replay.statusCode).toBe(200);
      const replayBody = replay.json() as Record<string, unknown>;
      expect(replayBody.partner_secret).toBeUndefined();
      expect(replayBody.partner_credentials_issued).toBe(true);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'invalid platform HMAC returns 401',
    async () => {
      const payload = JSON.stringify({
        schema_version: 1,
        link_challenge_id: crypto.randomUUID(),
        challenge_code: '000000',
        nazdikwala_vendor_id: crypto.randomUUID(),
        idempotency_key: crypto.randomUUID(),
      });
      const timestamp = String(Math.floor(Date.now() / 1000));
      const response = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: {
          'content-type': 'application/json',
          'x-integration-timestamp': timestamp,
          'x-integration-signature': 'deadbeef',
        },
        payload,
      });
      expect(response.statusCode).toBe(401);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'challenge locks after max failed attempts',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string };
      };
      const config = loadAppConfig();
      const max = config.integration?.operational.challengeMaxAttempts ?? 5;

      for (let i = 0; i < max; i += 1) {
        const authorizePayload = {
          schema_version: 1,
          link_challenge_id: initBody.data.link_challenge_id,
          challenge_code: '000000',
          nazdikwala_vendor_id: crypto.randomUUID(),
          idempotency_key: crypto.randomUUID(),
        };
        const signed = signPlatformRequest(platformSecret, authorizePayload);
        await app.inject({
          method: 'POST',
          url: `${prefix}/link/authorize`,
          headers: signed.headers,
          payload: signed.payload,
        });
      }

      const finalPayload = {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: '000000',
        nazdikwala_vendor_id: crypto.randomUUID(),
        idempotency_key: crypto.randomUUID(),
      };
      const signed = signPlatformRequest(platformSecret, finalPayload);
      const locked = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(locked.statusCode).toBe(409);
      const body = locked.json() as { error: { code: string } };
      expect(body.error.code).toBe('CHALLENGE_LOCKED');
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'disconnect revokes partner HMAC',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const vendor = crypto.randomUUID();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: {
          link_challenge_id: string;
          challenge_code: string;
        };
      };
      const signedAuthorize = signPlatformRequest(platformSecret, {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      });
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };
      const signedComplete = signPlatformRequest(platformSecret, {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendor,
        integration_id: authBody.integration_id,
        idempotency_key: crypto.randomUUID(),
      });
      const completed = await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });
      const completeBody = completed.json() as {
        partner_secret: string;
        integration_id: string;
      };

      const disconnect = await app.inject({
        method: 'POST',
        url: `${prefix}/disconnect`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          idempotency_key: crypto.randomUUID(),
        },
      });
      expect(disconnect.statusCode).toBe(200);

      const signedPing = signPartnerRequest(
        completeBody.partner_secret,
        completeBody.integration_id,
        {},
      );
      const ping = await app.inject({
        method: 'POST',
        url: `${prefix}/partner/ping`,
        headers: signedPing.headers,
        payload: signedPing.payload,
      });
      expect(ping.statusCode).toBe(403);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'partner nonce replay returns 409',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const vendor = crypto.randomUUID();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const signedAuthorize = signPlatformRequest(platformSecret, {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      });
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };
      const signedComplete = signPlatformRequest(platformSecret, {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendor,
        integration_id: authBody.integration_id,
        idempotency_key: crypto.randomUUID(),
      });
      const completed = await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });
      const completeBody = completed.json() as {
        partner_secret: string;
        integration_id: string;
      };

      const nonce = crypto.randomUUID();
      const signedPing = signPartnerRequest(
        completeBody.partner_secret,
        completeBody.integration_id,
        {},
        nonce,
      );
      const first = await app.inject({
        method: 'POST',
        url: `${prefix}/partner/ping`,
        headers: signedPing.headers,
        payload: signedPing.payload,
      });
      expect(first.statusCode).toBe(200);

      const replay = await app.inject({
        method: 'POST',
        url: `${prefix}/partner/ping`,
        headers: signedPing.headers,
        payload: signedPing.payload,
      });
      expect(replay.statusCode).toBe(409);

      await disconnectIfConnected();
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'platform secret rotation accepts old secret during overlap',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const oldSecret = platformSecret;

      const rotate = await app.inject({
        method: 'POST',
        url: `${prefix}/platform-secret/rotate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          idempotency_key: crypto.randomUUID(),
        },
      });
      expect(rotate.statusCode).toBe(200);
      const rotateBody = rotate.json() as {
        data: { platform_secret: string };
      };
      const newSecret = rotateBody.data.platform_secret;

      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const vendor = crypto.randomUUID();
      const authorizePayload = {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      };
      const oldSigned = signPlatformRequest(oldSecret, authorizePayload);
      const oldAuth = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: oldSigned.headers,
        payload: oldSigned.payload,
      });
      expect(oldAuth.statusCode).toBe(200);

      const initiated2 = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      expect(initiated2.statusCode).toBe(200);
      const init2 = initiated2.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const newSigned = signPlatformRequest(newSecret, {
        schema_version: 1,
        link_challenge_id: init2.data.link_challenge_id,
        challenge_code: init2.data.challenge_code,
        nazdikwala_vendor_id: crypto.randomUUID(),
        idempotency_key: crypto.randomUUID(),
      });
      const newAuth = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: newSigned.headers,
        payload: newSigned.payload,
      });
      expect(newAuth.statusCode).toBe(200);

      platformSecret = newSecret;
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'authorize idempotent replay returns cached payload',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const vendor = crypto.randomUUID();
      const idem = crypto.randomUUID();
      const authorizePayload = {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: idem,
      };
      const signed = signPlatformRequest(platformSecret, authorizePayload);
      const first = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(first.statusCode).toBe(200);
      const firstBody = first.json() as { authorization_code: string };
      const replay = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signed.headers,
        payload: signed.payload,
      });
      expect(replay.statusCode).toBe(200);
      const replayBody = replay.json() as { authorization_code: string };
      expect(replayBody.authorization_code).toBe(firstBody.authorization_code);
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'credentials rotate idempotent replay omits partner_secret',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const vendor = crypto.randomUUID();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const signedAuthorize = signPlatformRequest(platformSecret, {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      });
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };
      const signedComplete = signPlatformRequest(platformSecret, {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendor,
        integration_id: authBody.integration_id,
        idempotency_key: crypto.randomUUID(),
      });
      await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });

      const rotateKey = crypto.randomUUID();
      const rotatePayload = {
        schema_version: 1,
        idempotency_key: rotateKey,
      };
      const first = await app.inject({
        method: 'POST',
        url: `${prefix}/credentials/rotate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: rotatePayload,
      });
      expect(first.statusCode).toBe(200);
      const firstBody = first.json() as {
        data: { partner_secret?: string };
      };
      expect(firstBody.data.partner_secret).toBeTruthy();

      const replay = await app.inject({
        method: 'POST',
        url: `${prefix}/credentials/rotate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: rotatePayload,
      });
      expect(replay.statusCode).toBe(200);
      const replayBody = replay.json() as {
        data: { partner_secret?: string };
      };
      expect(replayBody.data.partner_secret).toBeUndefined();
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'reconnect idempotent replay omits partner_secret',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const vendor = crypto.randomUUID();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      const initBody = initiated.json() as {
        data: { link_challenge_id: string; challenge_code: string };
      };
      const signedAuthorize = signPlatformRequest(platformSecret, {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendor,
        idempotency_key: crypto.randomUUID(),
      });
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      const authBody = authorized.json() as {
        authorization_code: string;
        integration_id: string;
      };
      const signedComplete = signPlatformRequest(platformSecret, {
        schema_version: 1,
        authorization_code: authBody.authorization_code,
        nazdikwala_vendor_id: vendor,
        integration_id: authBody.integration_id,
        idempotency_key: crypto.randomUUID(),
      });
      await app.inject({
        method: 'POST',
        url: `${prefix}/link/complete`,
        headers: signedComplete.headers,
        payload: signedComplete.payload,
      });
      await app.inject({
        method: 'POST',
        url: `${prefix}/disconnect`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          idempotency_key: crypto.randomUUID(),
        },
      });

      const reconnectKey = crypto.randomUUID();
      const reconnectPayload = {
        schema_version: 1,
        nazdikwala_vendor_id: vendor,
        idempotency_key: reconnectKey,
      };
      const first = await app.inject({
        method: 'POST',
        url: `${prefix}/reconnect`,
        headers: jsonAuthHeaders(ownerToken),
        payload: reconnectPayload,
      });
      expect(first.statusCode).toBe(200);
      const firstBody = first.json() as {
        data: { partner_secret?: string; integration_id: string };
      };
      expect(firstBody.data.partner_secret).toBeTruthy();

      const replay = await app.inject({
        method: 'POST',
        url: `${prefix}/reconnect`,
        headers: jsonAuthHeaders(ownerToken),
        payload: reconnectPayload,
      });
      expect(replay.statusCode).toBe(200);
      const replayBody = replay.json() as {
        data: { partner_secret?: string; status: string };
      };
      expect(replayBody.data.partner_secret).toBeUndefined();
      expect(replayBody.data.status).toBe('CONNECTED');
    },
    INTEGRATION_TIMEOUT_MS,
  );

  test(
    'link initiate embeds code in qr_payload and preview does not consume challenge',
    async () => {
      await disconnectIfConnected();
      resetIntegrationRateLimitsForTests();
      const initiated = await app.inject({
        method: 'POST',
        url: `${prefix}/link/initiate`,
        headers: jsonAuthHeaders(ownerToken),
        payload: {
          schema_version: 1,
          business_id: businessId,
          idempotency_key: crypto.randomUUID(),
        },
      });
      expect(initiated.statusCode).toBe(200);
      const initBody = initiated.json() as {
        data: {
          link_challenge_id: string;
          challenge_code: string;
          qr_payload: string;
        };
      };
      expect(initBody.data.qr_payload).toMatch(
        /^billingbaba:\/\/pairing\/v1\/[A-Za-z0-9_-]+$/,
      );

      const previewPayload = {
        schema_version: 1 as const,
        challenge_code: initBody.data.challenge_code,
      };
      const signedPreview = signPlatformRequest(platformSecret, previewPayload);
      const preview = await app.inject({
        method: 'POST',
        url: `${prefix}/link/preview`,
        headers: signedPreview.headers,
        payload: signedPreview.payload,
      });
      expect(preview.statusCode).toBe(200);
      const previewBody = preview.json() as {
        link_challenge_id: string;
        business_display_name: string;
      };
      expect(previewBody.link_challenge_id).toBe(
        initBody.data.link_challenge_id,
      );
      expect(previewBody.business_display_name).toBeTruthy();

      const signedAuthorize = signPlatformRequest(platformSecret, {
        schema_version: 1,
        link_challenge_id: initBody.data.link_challenge_id,
        challenge_code: initBody.data.challenge_code,
        nazdikwala_vendor_id: vendorId,
        idempotency_key: crypto.randomUUID(),
      });
      const authorized = await app.inject({
        method: 'POST',
        url: `${prefix}/link/authorize`,
        headers: signedAuthorize.headers,
        payload: signedAuthorize.payload,
      });
      expect(authorized.statusCode).toBe(200);
    },
    INTEGRATION_TIMEOUT_MS,
  );
});
