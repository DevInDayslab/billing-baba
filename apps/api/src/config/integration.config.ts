import { z } from 'zod';

const emptyToUndefined = (value: unknown) =>
  value === '' || value === undefined ? undefined : value;

/** Operational defaults — not overridable via environment. */
export const INTEGRATION_OPERATIONAL_DEFAULTS = {
  challengeTtlMinutes: 15,
  authCodeTtlSeconds: 120,
  challengeMaxAttempts: 5,
  platformSecretGraceHours: 24,
  credentialRotationGraceHours: 24,
  authorizeRateLimitPerChallenge: 10,
  authorizeRateLimitPerIp: 30,
} as const;

export type IntegrationOperationalSettings =
  typeof INTEGRATION_OPERATIONAL_DEFAULTS;

const integrationEnvSchema = z.object({
  INTEGRATION_SECRET_ENCRYPTION_KEY: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  /** Verifies Platform-HMAC on requests from Nazdikwala to Billing Baba. */
  NAZDIKWALA_INTEGRATION_PLATFORM_SECRET: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
});

export type IntegrationConfig = {
  enabled: boolean;
  secretEncryptionKey: Buffer;
  /** Bootstrap for verifying Nazdikwala → Billing Baba platform HMAC (DB takes precedence after bootstrap). */
  nazdikwalaIntegrationPlatformSecret: string;
  operational: IntegrationOperationalSettings;
};

function decodeEncryptionKey(b64: string): Buffer {
  const key = Buffer.from(b64, 'base64');
  if (key.length !== 32) {
    throw new Error(
      'INTEGRATION_SECRET_ENCRYPTION_KEY must be base64 encoding of exactly 32 bytes',
    );
  }
  return key;
}

export function loadIntegrationConfig(
  env: NodeJS.ProcessEnv = process.env,
): IntegrationConfig | null {
  const parsed = integrationEnvSchema.safeParse(env);
  if (!parsed.success) {
    return null;
  }
  const {
    INTEGRATION_SECRET_ENCRYPTION_KEY,
    NAZDIKWALA_INTEGRATION_PLATFORM_SECRET,
  } = parsed.data;
  if (!INTEGRATION_SECRET_ENCRYPTION_KEY || !NAZDIKWALA_INTEGRATION_PLATFORM_SECRET) {
    return null;
  }

  return {
    enabled: true,
    secretEncryptionKey: decodeEncryptionKey(INTEGRATION_SECRET_ENCRYPTION_KEY),
    nazdikwalaIntegrationPlatformSecret:
      NAZDIKWALA_INTEGRATION_PLATFORM_SECRET,
    operational: { ...INTEGRATION_OPERATIONAL_DEFAULTS },
  };
}
