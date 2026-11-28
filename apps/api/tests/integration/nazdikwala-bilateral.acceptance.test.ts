import 'dotenv/config';
import crypto from 'node:crypto';
import { beforeAll, describe, expect, test } from 'bun:test';
import {
  applyIntegrationTestEnv,
  signPlatformRequest,
} from '../helpers/integration-hmac';
import { canRunDbTests, INTEGRATION_TIMEOUT_MS } from '../helpers/env';

const acceptance = process.env.REQUIRE_INTEGRATION_ACCEPTANCE === '1';
const bbBase =
  process.env.BILLING_BABA_E2E_URL?.replace(/\/$/, '') ??
  process.env.BILLING_BABA_API_BASE_URL?.replace(/\/$/, '');

if (acceptance) {
  const missing: string[] = [];
  if (!canRunDbTests) {
    missing.push('DATABASE_URL (BB)');
  }
  if (!bbBase) {
    missing.push('BILLING_BABA_E2E_URL');
  }
  if (missing.length > 0) {
    throw new Error(
      `REQUIRE_INTEGRATION_ACCEPTANCE=1 but missing: ${missing.join(', ')}`,
    );
  }
}

describe.skipIf(!acceptance && !bbBase)(
  'Nazdikwala bilateral acceptance',
  () => {
    let platformSecret: string;
    let ownerToken: string;
    let businessId: string;

    beforeAll(async () => {
      if (acceptance) {
        const fromEnv =
          process.env.INTEGRATION_PLATFORM_SECRET ??
          process.env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET;
        if (!fromEnv) {
          throw new Error(
            'REQUIRE_INTEGRATION_ACCEPTANCE=1 requires INTEGRATION_PLATFORM_SECRET (same on BB and NW)',
          );
        }
        platformSecret = fromEnv;
      } else {
        platformSecret = applyIntegrationTestEnv().platformSecret;
      }
      ownerToken = process.env.BB_E2E_OWNER_TOKEN ?? '';
      businessId = process.env.BB_E2E_BUSINESS_ID ?? '';
      if (acceptance && (!ownerToken || !businessId)) {
        throw new Error(
          'REQUIRE_INTEGRATION_ACCEPTANCE=1 requires BB_E2E_OWNER_TOKEN and BB_E2E_BUSINESS_ID',
        );
      }
    });

    test(
      'BB HTTP link initiate responds when acceptance env is set',
      async () => {
        if (!ownerToken || !businessId || !bbBase) {
          return;
        }
        const statusRes = await fetch(
          `${bbBase}/integrations/nazdikwala/status`,
          {
            headers: { authorization: `Bearer ${ownerToken}` },
          },
        );
        if (statusRes.status === 200) {
          const statusJson = (await statusRes.json()) as {
            data: { connected: boolean };
          };
          if (statusJson.data.connected) {
            await fetch(`${bbBase}/integrations/nazdikwala/disconnect`, {
              method: 'POST',
              headers: {
                authorization: `Bearer ${ownerToken}`,
                'content-type': 'application/json',
              },
              body: JSON.stringify({
                schema_version: 1,
                idempotency_key: crypto.randomUUID(),
              }),
            });
          }
        }
        const response = await fetch(
          `${bbBase}/integrations/nazdikwala/link/initiate`,
          {
            method: 'POST',
            headers: {
              'content-type': 'application/json',
              authorization: `Bearer ${ownerToken}`,
            },
            body: JSON.stringify({
              schema_version: 1,
              business_id: businessId,
              idempotency_key: crypto.randomUUID(),
            }),
          },
        );
        expect(response.status).toBe(200);
        const json = (await response.json()) as {
          data: { link_challenge_id: string; challenge_code: string };
        };
        expect(json.data.link_challenge_id).toBeTruthy();
        expect(json.data.challenge_code).toMatch(/^\d{6}$/);

        if (!acceptance) {
          const vendorId =
            process.env.NAZDIKWALA_E2E_VENDOR_ID ?? crypto.randomUUID();
          const authorizePayload = {
            schema_version: 1,
            link_challenge_id: json.data.link_challenge_id,
            challenge_code: json.data.challenge_code,
            nazdikwala_vendor_id: vendorId,
            idempotency_key: crypto.randomUUID(),
          };
          const signed = signPlatformRequest(platformSecret, authorizePayload);
          const authRes = await fetch(
            `${bbBase}/integrations/nazdikwala/link/authorize`,
            {
              method: 'POST',
              headers: signed.headers,
              body: signed.payload,
            },
          );
          expect(authRes.status).toBe(200);
        }
      },
      INTEGRATION_TIMEOUT_MS,
    );
  },
);
