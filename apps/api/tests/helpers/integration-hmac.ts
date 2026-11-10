import crypto from 'node:crypto';
import { computeIntegrationHmac } from '../../src/modules/integrations/shared/integration-hmac';

export function integrationTestSecrets(): {
  encryptionKey: string;
  platformSecret: string;
} {
  return {
    encryptionKey: crypto.randomBytes(32).toString('base64'),
    platformSecret: crypto.randomBytes(24).toString('base64url'),
  };
}

export function applyIntegrationTestEnv(): {
  encryptionKey: string;
  platformSecret: string;
} {
  const secrets = integrationTestSecrets();
  process.env.INTEGRATION_SECRET_ENCRYPTION_KEY = secrets.encryptionKey;
  process.env.INTEGRATION_PLATFORM_SECRET = secrets.platformSecret;
  delete process.env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET;
  delete process.env.BILLING_BABA_INTEGRATION_PLATFORM_SECRET;
  return secrets;
}

export function signPlatformRequest(
  secret: string,
  body: unknown,
): { headers: Record<string, string>; payload: string } {
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(secret, timestamp, payload);
  return {
    payload,
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': signature,
    },
  };
}

export function signPartnerRequest(
  secret: string,
  integrationId: string,
  body: unknown,
  nonce?: string,
): { headers: Record<string, string>; payload: string } {
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(secret, timestamp, payload);
  return {
    payload,
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': signature,
      'x-integration-integration-id': integrationId,
      'x-integration-nonce': nonce ?? crypto.randomUUID(),
    },
  };
}
