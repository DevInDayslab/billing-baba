import { createPrivateKey, createPublicKey, sign, verify } from 'node:crypto';
import type { AccountEntitlementsResponse } from '../../modules/auth/auth.types';

/**
 * Server-signed licence the app stores for offline use. The app holds only the
 * public key, so it can detect any change to this payload but cannot create one.
 * See docs/superpowers/specs/2026-12-05-offline-licence-policy-design.md.
 */
export type LicenceTokenPayload = {
  account_id: string;
  licensed: boolean;
  plan: string;
  expires_at: string | null;
  verified_at: string;
  offline_policy: {
    enforced: boolean;
    max_offline_days: 14;
    grace_days: 3;
  };
  iat: number;
};

export type LicenceSigningConfig = {
  privateKeyPem: string;
  keyId: string;
  /** false only as an emergency switch: skips the 14 + 3 day offline rule. */
  enforced: boolean;
};

export function buildLicencePayload(input: {
  accountId: string;
  entitlements: AccountEntitlementsResponse;
  now: Date;
  enforced: boolean;
}): LicenceTokenPayload {
  return {
    account_id: input.accountId,
    licensed: input.entitlements.licensed,
    plan: input.entitlements.plan,
    expires_at: input.entitlements.expiresAt,
    verified_at: input.now.toISOString(),
    offline_policy: {
      enforced: input.enforced,
      max_offline_days: 14,
      grace_days: 3,
    },
    iat: Math.floor(input.now.getTime() / 1000),
  };
}

function encodeJson(value: unknown): string {
  return Buffer.from(JSON.stringify(value), 'utf8').toString('base64url');
}

export function signLicenceToken(
  payload: LicenceTokenPayload,
  config: LicenceSigningConfig,
): string {
  const header = encodeJson({ alg: 'EdDSA', typ: 'JWT', kid: config.keyId });
  const body = encodeJson(payload);
  const signingInput = `${header}.${body}`;
  const signature = sign(
    null,
    Buffer.from(signingInput, 'ascii'),
    createPrivateKey(config.privateKeyPem),
  );
  return `${signingInput}.${signature.toString('base64url')}`;
}

/** For tests and tooling; the app does its own verification. */
export function verifyLicenceToken(
  token: string,
  publicKeyPem: string,
): LicenceTokenPayload | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [header, body, signature] = parts as [string, string, string];
  try {
    const ok = verify(
      null,
      Buffer.from(`${header}.${body}`, 'ascii'),
      createPublicKey(publicKeyPem),
      Buffer.from(signature, 'base64url'),
    );
    if (!ok) return null;
    return JSON.parse(
      Buffer.from(body, 'base64url').toString('utf8'),
    ) as LicenceTokenPayload;
  } catch {
    return null;
  }
}

/** Signed licence for `/auth/me`, or undefined when signing is not configured. */
export function licenceTokenFor(
  accountId: string,
  entitlements: AccountEntitlementsResponse,
  config: LicenceSigningConfig | null,
  now: Date = new Date(),
): string | undefined {
  if (!config) return undefined;
  return signLicenceToken(
    buildLicencePayload({
      accountId,
      entitlements,
      now,
      enforced: config.enforced,
    }),
    config,
  );
}

/**
 * Reads LICENCE_SIGNING_PRIVATE_KEY (PEM; literal `\n` allowed),
 * LICENCE_SIGNING_KEY_ID and OFFLINE_POLICY_ENFORCED (default true).
 */
export function parseLicenceSigningEnv(
  env: Record<string, string | undefined>,
): LicenceSigningConfig | null {
  const key = env.LICENCE_SIGNING_PRIVATE_KEY?.trim();
  const keyId = env.LICENCE_SIGNING_KEY_ID?.trim();
  if (!key || !keyId) return null;
  const enforcedRaw = env.OFFLINE_POLICY_ENFORCED?.trim().toLowerCase();
  return {
    privateKeyPem: key.replace(/\\n/g, '\n'),
    keyId,
    enforced:
      enforcedRaw === undefined || enforcedRaw === ''
        ? true
        : enforcedRaw !== 'false',
  };
}
