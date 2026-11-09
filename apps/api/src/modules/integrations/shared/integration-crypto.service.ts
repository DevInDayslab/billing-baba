import crypto from 'node:crypto';
import type { IntegrationConfig } from '../../../config/integration.config';
import { IntegrationErrors } from './integration-errors';

export function encryptWithIntegrationKey(
  key: Buffer,
  plaintext: string,
): string {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const encrypted = Buffer.concat([
    cipher.update(plaintext, 'utf8'),
    cipher.final(),
  ]);
  const tag = cipher.getAuthTag();
  return Buffer.concat([iv, tag, encrypted]).toString('base64');
}

export function decryptWithIntegrationKey(
  key: Buffer,
  ciphertext: string,
): string {
  const data = Buffer.from(ciphertext, 'base64');
  const iv = data.subarray(0, 12);
  const tag = data.subarray(12, 28);
  const encrypted = data.subarray(28);
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);
  decipher.setAuthTag(tag);
  return Buffer.concat([
    decipher.update(encrypted),
    decipher.final(),
  ]).toString('utf8');
}

export function generatePartnerSecret(): string {
  return crypto.randomBytes(32).toString('base64url');
}

export function encryptPartnerSecret(
  integration: IntegrationConfig,
  plaintext: string,
): string {
  return encryptWithIntegrationKey(integration.secretEncryptionKey, plaintext);
}

export function decryptPartnerSecret(
  integration: IntegrationConfig,
  ciphertext: string,
): string {
  return decryptWithIntegrationKey(integration.secretEncryptionKey, ciphertext);
}

export function hashChallengeCode(
  linkChallengeId: string,
  code: string,
  integration: IntegrationConfig,
): string {
  const pepper = integration.secretEncryptionKey.toString('base64');
  return crypto
    .createHash('sha256')
    .update(`${linkChallengeId}:${code}:${pepper}`)
    .digest('hex');
}

/** v5.3 code-only preview lookup — peppered, without challenge id in the key. */
export function hashChallengeCodeLookup(
  code: string,
  integration: IntegrationConfig,
): string {
  const pepper = integration.secretEncryptionKey.toString('base64');
  return crypto
    .createHash('sha256')
    .update(`pairing:${code}:${pepper}`)
    .digest('hex');
}

export function verifyChallengeCode(
  linkChallengeId: string,
  code: string,
  codeHash: string,
  integration: IntegrationConfig,
): boolean {
  const expected = hashChallengeCode(linkChallengeId, code, integration);
  try {
    const expectedBuf = Buffer.from(expected, 'hex');
    const actualBuf = Buffer.from(codeHash, 'hex');
    if (expectedBuf.length !== actualBuf.length) {
      return false;
    }
    return crypto.timingSafeEqual(expectedBuf, actualBuf);
  } catch {
    return false;
  }
}

export function hashOpaqueToken(token: string): string {
  return crypto.createHash('sha256').update(token).digest('hex');
}

export function generateSixDigitChallengeCode(): string {
  return String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
}

export function generateAuthorizationCode(): string {
  return crypto.randomBytes(32).toString('base64url');
}
