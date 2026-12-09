import { describe, expect, it } from 'bun:test';
import { generateKeyPairSync } from 'node:crypto';
import type { AccountEntitlementsResponse } from '../../../src/modules/auth/auth.types';
import {
  buildLicencePayload,
  licenceTokenFor,
  parseLicenceSigningEnv,
  signLicenceToken,
  verifyLicenceToken,
} from '../../../src/shared/entitlements/licence-token';

function keyPair() {
  const { privateKey, publicKey } = generateKeyPairSync('ed25519');
  return {
    privateKeyPem: privateKey.export({
      type: 'pkcs8',
      format: 'pem',
    }) as string,
    publicKeyPem: publicKey.export({ type: 'spki', format: 'pem' }) as string,
  };
}

const entitlements: AccountEntitlementsResponse = {
  provider: 'razorpay',
  autoRenews: null,
  environment: null,
  providerStatus: null,
  licensed: true,
  plan: 'pro',
  planName: 'Pro',
  status: 'active',
  expiresAt: '2027-01-31T00:00:00.000Z',
  remainingDays: 57,
  gstCompanyLimit: 2,
  gstCompanyCount: 1,
  maxGstCompaniesReached: false,
};

const now = new Date('2026-12-05T10:00:00.500Z');

function decodePart(part: string): unknown {
  return JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
}

describe('buildLicencePayload', () => {
  it('maps entitlements and stamps the server time', () => {
    const payload = buildLicencePayload({
      accountId: 'acc-1',
      entitlements,
      now,
      enforced: true,
    });
    expect(payload).toEqual({
      account_id: 'acc-1',
      licensed: true,
      plan: 'pro',
      expires_at: '2027-01-31T00:00:00.000Z',
      verified_at: '2026-12-05T10:00:00.500Z',
      offline_policy: { enforced: true, max_offline_days: 14, grace_days: 3 },
      iat: Math.floor(now.getTime() / 1000),
    });
  });

  it('carries enforced false unchanged', () => {
    const payload = buildLicencePayload({
      accountId: 'acc-1',
      entitlements,
      now,
      enforced: false,
    });
    expect(payload.offline_policy.enforced).toBe(false);
  });
});

describe('signLicenceToken', () => {
  it('produces an EdDSA JWS that verifies with the public key', () => {
    const keys = keyPair();
    const payload = buildLicencePayload({
      accountId: 'acc-1',
      entitlements,
      now,
      enforced: true,
    });
    const token = signLicenceToken(payload, {
      privateKeyPem: keys.privateKeyPem,
      keyId: 'k1',
      enforced: true,
    });
    const parts = token.split('.');
    expect(parts).toHaveLength(3);
    expect(decodePart(parts[0] as string)).toEqual({
      alg: 'EdDSA',
      typ: 'JWT',
      kid: 'k1',
    });
    expect(token).not.toContain('=');
    expect(verifyLicenceToken(token, keys.publicKeyPem)).toEqual(payload);
  });

  it('rejects a token whose payload was changed', () => {
    const keys = keyPair();
    const payload = buildLicencePayload({
      accountId: 'acc-1',
      entitlements,
      now,
      enforced: true,
    });
    const token = signLicenceToken(payload, {
      privateKeyPem: keys.privateKeyPem,
      keyId: 'k1',
      enforced: true,
    });
    const [h, , s] = token.split('.');
    const forged = Buffer.from(
      JSON.stringify({ ...payload, expires_at: '2099-01-01T00:00:00.000Z' }),
    ).toString('base64url');
    expect(verifyLicenceToken(`${h}.${forged}.${s}`, keys.publicKeyPem)).toBe(
      null,
    );
  });

  it('rejects a token checked with another key', () => {
    const keys = keyPair();
    const other = keyPair();
    const token = signLicenceToken(
      buildLicencePayload({
        accountId: 'acc-1',
        entitlements,
        now,
        enforced: true,
      }),
      { privateKeyPem: keys.privateKeyPem, keyId: 'k1', enforced: true },
    );
    expect(verifyLicenceToken(token, other.publicKeyPem)).toBe(null);
  });
});

describe('licenceTokenFor', () => {
  it('returns undefined when signing is not configured', () => {
    expect(licenceTokenFor('acc-1', entitlements, null, now)).toBeUndefined();
  });

  it('returns a verifiable token carrying the enforced flag', () => {
    const keys = keyPair();
    const token = licenceTokenFor(
      'acc-1',
      entitlements,
      { privateKeyPem: keys.privateKeyPem, keyId: 'k1', enforced: false },
      now,
    );
    const payload = verifyLicenceToken(token as string, keys.publicKeyPem);
    expect(payload?.account_id).toBe('acc-1');
    expect(payload?.offline_policy.enforced).toBe(false);
  });
});

describe('parseLicenceSigningEnv', () => {
  it('is null without a key or key id', () => {
    expect(parseLicenceSigningEnv({})).toBeNull();
    expect(
      parseLicenceSigningEnv({ LICENCE_SIGNING_PRIVATE_KEY: 'x' }),
    ).toBeNull();
  });

  it('defaults enforced to true and unescapes \n in the key', () => {
    expect(
      parseLicenceSigningEnv({
        LICENCE_SIGNING_PRIVATE_KEY: String.raw`a\nb`,
        LICENCE_SIGNING_KEY_ID: 'k1',
      }),
    ).toEqual({ privateKeyPem: 'a\nb', keyId: 'k1', enforced: true });
  });

  it('reads OFFLINE_POLICY_ENFORCED=false as the emergency switch', () => {
    expect(
      parseLicenceSigningEnv({
        LICENCE_SIGNING_PRIVATE_KEY: 'k',
        LICENCE_SIGNING_KEY_ID: 'k1',
        OFFLINE_POLICY_ENFORCED: 'false',
      })?.enforced,
    ).toBe(false);
  });
});
