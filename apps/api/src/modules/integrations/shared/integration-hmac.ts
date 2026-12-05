import crypto from 'node:crypto';
import { IntegrationErrors } from './integration-errors';

const TIMESTAMP_SKEW_SECONDS = 300;

export function computeIntegrationHmac(
  secret: string,
  timestamp: string,
  rawBody: string,
): string {
  const signedPayload = `${timestamp}.${rawBody}`;
  return crypto
    .createHmac('sha256', secret)
    .update(signedPayload)
    .digest('hex');
}

export function verifyHmacSignature(
  secret: string,
  timestamp: string,
  rawBody: string,
  signature: string,
): boolean {
  const expected = computeIntegrationHmac(secret, timestamp, rawBody);
  try {
    const expectedBuf = Buffer.from(expected, 'hex');
    const actualBuf = Buffer.from(signature.toLowerCase(), 'hex');
    if (expectedBuf.length !== actualBuf.length) {
      return false;
    }
    return crypto.timingSafeEqual(expectedBuf, actualBuf);
  } catch {
    return false;
  }
}

export function assertTimestampSkew(timestamp: string): void {
  const parsed = Number.parseInt(timestamp, 10);
  if (!Number.isFinite(parsed)) {
    throw IntegrationErrors.timestampSkew();
  }
  const now = Math.floor(Date.now() / 1000);
  if (Math.abs(now - parsed) > TIMESTAMP_SKEW_SECONDS) {
    throw IntegrationErrors.timestampSkew();
  }
}

export function verifyPlatformHmacWithSecrets(
  secrets: string[],
  rawBody: string,
  timestamp: string | undefined,
  signature: string | undefined,
): void {
  if (!timestamp || !signature) {
    throw IntegrationErrors.signatureInvalid();
  }
  assertTimestampSkew(timestamp);
  if (secrets.length === 0) {
    throw IntegrationErrors.notConfigured();
  }
  const valid = secrets.some((secret) =>
    verifyHmacSignature(secret, timestamp, rawBody, signature),
  );
  if (!valid) {
    throw IntegrationErrors.signatureInvalid();
  }
}
