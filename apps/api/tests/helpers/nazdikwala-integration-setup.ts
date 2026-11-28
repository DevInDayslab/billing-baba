import crypto from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { loadAppConfig } from '../../src/config/app_config';
import { signPlatformRequest } from './integration-hmac';
import { jsonAuthHeaders, login } from './app';

export type NazdikwalaTestLink = {
  ownerToken: string;
  businessId: string;
  integrationId: string;
  partnerSecret: string;
  vendorId: string;
  integrationPrefix: string;
  webhooksPrefix: string;
};

export async function connectNazdikwalaForTests(
  app: FastifyInstance,
  platformSecret: string,
): Promise<NazdikwalaTestLink> {
  const ownerToken = await login(app);
  const config = loadAppConfig();
  const integrationPrefix = `${config.apiPrefix}/integrations/nazdikwala`;
  const webhooksPrefix = `${config.apiPrefix}/webhooks/nazdikwala`;

  const me = await app.inject({
    method: 'GET',
    url: `${config.apiPrefix}/auth/me`,
    headers: jsonAuthHeaders(ownerToken),
  });
  const businessId = (
    me.json() as { data: { businesses: Array<{ id: string }> } }
  ).data.businesses[0]?.id;
  if (!businessId) {
    throw new Error('Test user has no business');
  }

  const initiate = await app.inject({
    method: 'POST',
    url: `${integrationPrefix}/link/initiate`,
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
    url: `${integrationPrefix}/link/authorize`,
    headers: authSigned.headers,
    payload: authSigned.payload,
  });
  const authBody = authRes.json() as {
    integration_id: string;
    authorization_code: string;
  };
  const completePayload = {
    schema_version: 1,
    authorization_code: authBody.authorization_code,
    nazdikwala_vendor_id: vendorId,
    integration_id: authBody.integration_id,
    idempotency_key: crypto.randomUUID(),
    nazdikwala_partner_secret: `nw-out-${authBody.integration_id}`,
  };
  const completeSigned = signPlatformRequest(platformSecret, completePayload);
  const completeRes = await app.inject({
    method: 'POST',
    url: `${integrationPrefix}/link/complete`,
    headers: completeSigned.headers,
    payload: completeSigned.payload,
  });
  const completeJson = completeRes.json() as { partner_secret?: string };
  const partnerSecret =
    completeJson.partner_secret ?? `test-partner-${authBody.integration_id}`;

  return {
    ownerToken,
    businessId,
    integrationId: authBody.integration_id,
    partnerSecret,
    vendorId,
    integrationPrefix,
    webhooksPrefix,
  };
}
