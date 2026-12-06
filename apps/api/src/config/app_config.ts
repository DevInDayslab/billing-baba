import { z } from 'zod';
import {
  type LicenceSigningConfig,
  parseLicenceSigningEnv,
} from '../shared/entitlements/licence-token';
import {
  type IntegrationConfig,
  loadIntegrationConfig,
} from './integration.config';

const emptyToUndefined = (value: unknown) =>
  value === '' || value === undefined ? undefined : value;

const envSchema = z.object({
  APP_NAME: z.string().min(1, 'APP_NAME is required'),
  NODE_ENV: z.enum(['development', 'production', 'test'], {
    message: 'NODE_ENV must be development, production, or test',
  }),
  HOST: z.string().min(1, 'HOST is required'),
  PORT: z.coerce
    .number({ message: 'PORT must be a number' })
    .int()
    .positive('PORT must be a positive integer'),
  API_PREFIX: z
    .string()
    .min(1, 'API_PREFIX is required')
    .refine((value) => value.startsWith('/'), {
      message: 'API_PREFIX must start with /',
    }),
  LOG_LEVEL: z.enum(
    ['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'],
    { message: 'LOG_LEVEL is invalid' },
  ),
  DATABASE_URL: z.preprocess(
    emptyToUndefined,
    z.string().url('DATABASE_URL must be a valid URL').optional(),
  ),
  JWT_SECRET: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  JWT_REFRESH_SECRET: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  MSG91_AUTH_KEY: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  GSTVERIFY_API_KEY: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  RAZORPAY_KEY_ID: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  RAZORPAY_KEY_SECRET: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  RAZORPAY_WEBHOOK_SECRET: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  /** Apple App Store (StoreKit 2) — all optional; Apple billing is off unless APPLE_BUNDLE_ID is set. */
  APPLE_BUNDLE_ID: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  APPLE_APP_APPLE_ID: z.preprocess(
    emptyToUndefined,
    z.coerce.number().int().positive().optional(),
  ),
  /** JSON object: { "<apple product id>": <plan durationDays> }, e.g. {"com.billingbaba.pro.1m":30} */
  APPLE_PRODUCT_PLAN_MAP: z.preprocess(
    emptyToUndefined,
    z.string().min(2).optional(),
  ),
  APPLE_IAP_KEY_ID: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  APPLE_IAP_ISSUER_ID: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  /** Contents of the App Store Connect .p8 key (server only). */
  APPLE_IAP_PRIVATE_KEY: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  ENABLE_DEV_LOGIN: z.preprocess((value) => {
    if (value === '' || value === undefined) return false;
    if (typeof value === 'string') {
      return value.toLowerCase() === 'true';
    }
    return Boolean(value);
  }, z.boolean().default(false)),
  /** App Review access: a single phone + fixed OTP accepted by /auth/review-login. */
  REVIEW_LOGIN_PHONE: z.preprocess(
    emptyToUndefined,
    z.string().min(10).optional(),
  ),
  REVIEW_LOGIN_OTP: z.preprocess(
    emptyToUndefined,
    z.string().min(4).max(8).optional(),
  ),
  CORS_ORIGINS: z.preprocess(emptyToUndefined, z.string().optional()),
  APP_VERSION: z.preprocess(emptyToUndefined, z.string().optional()),
  WEBSITE_URL: z.preprocess(
    emptyToUndefined,
    z.string().url('WEBSITE_URL must be a valid URL').optional(),
  ),
  PUBLIC_API_URL: z.preprocess(
    emptyToUndefined,
    z.string().url('PUBLIC_API_URL must be a valid URL').optional(),
  ),
  INVITATION_EXPIRY_HOURS: z.preprocess((value) => {
    if (value !== '' && value !== undefined) return Number(value);
    const days = process.env.INVITATION_EXPIRY_DAYS;
    if (days !== '' && days !== undefined) return Number(days) * 24;
    return 24;
  }, z.number().int().positive().default(24)),
  /** @deprecated Prefer INVITATION_EXPIRY_HOURS (days are converted to hours at startup). */
  INVITATION_EXPIRY_DAYS: z.preprocess((value) => {
    if (value === '' || value === undefined) return undefined;
    return Number(value);
  }, z.number().int().positive().optional()),
  NOTIFICATION_PROVIDER: z.preprocess(
    emptyToUndefined,
    z.enum(['console', 'twilio']).optional(),
  ),
  TWILIO_ACCOUNT_SID: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_AUTH_TOKEN: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_PHONE_NUMBER: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_INVOICE_NOTIFICATION: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_PAYMENT_REMINDER: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_PAYMENT_CONFIRMATION: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_TRANSACTION_NOTIFICATION: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_BUSINESS_INVITATION: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  TWILIO_CONTENT_SID_PAYMENT_LINK: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  /** Twilio Content SID for pending to-do reminders (WhatsApp utility template). */
  TWILIO_CONTENT_SID_TODO_REMINDER: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  /** Approved template: {{1}} name, {{2}} plan, {{3}} expiry date. */
  TWILIO_CONTENT_SID_RENEWAL_REMINDER: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  INVOICE_SHARE_EXPIRY_DAYS: z.preprocess((value) => {
    if (value === '' || value === undefined) return 90;
    return Number(value);
  }, z.number().int().positive().default(90)),
  /** Billing Baba AI inbound WhatsApp: off (default) | log (store only) | echo (dev: reply with the received text) | assistant (Billing Baba AI). */
  WHATSAPP_ASSISTANT_MODE: z.preprocess(
    emptyToUndefined,
    z.enum(['off', 'log', 'echo', 'assistant']).optional(),
  ),
  NOTIFICATION_IDEMPOTENCY_TTL_HOURS: z.preprocess((value) => {
    if (value === '' || value === undefined) return 24;
    return Number(value);
  }, z.number().int().positive().default(24)),
  S3_ENDPOINT: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  S3_BUCKET: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  S3_REGION: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  S3_ACCESS_KEY_ID: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  S3_SECRET_ACCESS_KEY: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  S3_FORCE_PATH_STYLE: z.preprocess((value) => {
    if (value === '' || value === undefined) return true;
    if (typeof value === 'string') {
      return value.toLowerCase() === 'true';
    }
    return Boolean(value);
  }, z.boolean().default(true)),
  S3_SSL: z.preprocess((value) => {
    if (value === '' || value === undefined) return true;
    if (typeof value === 'string') {
      return value.toLowerCase() === 'true';
    }
    return Boolean(value);
  }, z.boolean().default(true)),
  S3_PUBLIC_BASE_URL: z.preprocess(
    emptyToUndefined,
    z.string().url('S3_PUBLIC_BASE_URL must be a valid URL').optional(),
  ),
  /** Publicly reachable S3 endpoint used when signing client upload/download URLs. */
  S3_PUBLIC_ENDPOINT: z.preprocess(
    emptyToUndefined,
    z.string().min(1).optional(),
  ),
  STORAGE_MAX_FILE_BYTES: z.preprocess((value) => {
    if (value === '' || value === undefined) return 10_485_760;
    return Number(value);
  }, z.number().int().positive().default(10_485_760)),
  STORAGE_UPLOAD_URL_TTL_SECONDS: z.preprocess((value) => {
    if (value === '' || value === undefined) return 900;
    return Number(value);
  }, z.number().int().positive().default(900)),
  STORAGE_DOWNLOAD_URL_TTL_SECONDS: z.preprocess((value) => {
    if (value === '' || value === undefined) return 3600;
    return Number(value);
  }, z.number().int().positive().default(3600)),
  /** Admin panel: its own signing secret, never shared with customer JWTs. */
  ADMIN_JWT_SECRET: z.preprocess(
    emptyToUndefined,
    z
      .string()
      .min(32, 'ADMIN_JWT_SECRET must be at least 32 characters')
      .optional(),
  ),
  /** Resend (https://resend.com) for admin password-reset emails. */
  RESEND_API_KEY: z.preprocess(emptyToUndefined, z.string().min(1).optional()),
  /** e.g. "Billing Baba <no-reply@example.com>"; the domain must be verified in Resend. */
  EMAIL_FROM: z.preprocess(emptyToUndefined, z.string().min(3).optional()),
  /** Public URL of the admin panel, used in reset links. */
  ADMIN_PANEL_URL: z.preprocess(emptyToUndefined, z.string().url().optional()),
  ENFORCE_ACCOUNT_LICENSE: z.preprocess((value) => {
    if (value === '' || value === undefined) return undefined;
    if (typeof value === 'string') {
      return value.toLowerCase() === 'true';
    }
    return Boolean(value);
  }, z.boolean().optional()),
});

export type AppConfig = {
  appName: string;
  version: string;
  host: string;
  port: number;
  apiPrefix: string;
  environment: 'development' | 'production' | 'test';
  logLevel: string;
  databaseUrl?: string;
  jwtSecret?: string;
  jwtRefreshSecret?: string;
  msg91AuthKey?: string;
  gstverifyApiKey?: string;
  razorpayKeyId?: string;
  razorpayKeySecret?: string;
  razorpayWebhookSecret?: string;
  apple: AppleConfig | null;
  enableDevLogin: boolean;
  reviewLoginPhone?: string;
  reviewLoginOtp?: string;
  corsOrigins: string[];
  websiteUrl: string;
  publicApiUrl?: string;
  invitationExpiryHours: number;
  notificationProvider: 'console' | 'twilio';
  twilioAccountSid?: string;
  twilioAuthToken?: string;
  twilioPhoneNumber?: string;
  twilioContentSidInvoiceNotification?: string;
  twilioContentSidPaymentReminder?: string;
  twilioContentSidTodoReminder?: string;
  twilioContentSidPaymentConfirmation?: string;
  twilioContentSidTransactionNotification?: string;
  twilioContentSidBusinessInvitation?: string;
  twilioContentSidPaymentLink?: string;
  twilioContentSidRenewalReminder?: string;
  invoiceShareExpiryDays: number;
  notificationIdempotencyTtlHours: number;
  whatsappAssistantMode: 'off' | 'log' | 'echo' | 'assistant';
  /** True when all required S3 credentials are present. */
  storageConfigured: boolean;
  s3Endpoint?: string;
  s3Bucket?: string;
  s3Region: string;
  s3AccessKeyId?: string;
  s3SecretAccessKey?: string;
  s3ForcePathStyle: boolean;
  s3Ssl: boolean;
  s3PublicBaseUrl?: string;
  /** When set, presigned PUT/GET URLs use this host (clients cannot reach VPC-only S3_ENDPOINT). */
  s3PublicEndpoint?: string;
  storageMaxFileBytes: number;
  storageUploadUrlTtlSeconds: number;
  storageDownloadUrlTtlSeconds: number;
  enforceAccountLicense: boolean;
  /** Null when ADMIN_JWT_SECRET is unset: admin routes then answer 503. */
  admin: AdminConfig | null;
  /** Null when the licence signing key is unset: `/auth/me` then omits licence_token. */
  licenceSigning: LicenceSigningConfig | null;
  integration: IntegrationConfig | null;
};

export type AdminConfig = {
  jwtSecret: string;
  /** Set only when Resend, the sender address and the panel URL are all configured. */
  email: { resendApiKey: string; from: string; panelUrl: string } | null;
};

export type AppleConfig = {
  bundleId: string;
  appAppleId?: number;
  /** productId → plan durationDays */
  productPlanMap: Record<string, number>;
  /** Present only when the Server API key is configured. */
  serverApi?: { keyId: string; issuerId: string; privateKey: string };
};

function resolveAppleConfig(
  env: z.infer<typeof envSchema>,
): AppleConfig | null {
  if (!env.APPLE_BUNDLE_ID) {
    return null;
  }
  if (!env.APPLE_PRODUCT_PLAN_MAP) {
    throw new Error(
      'APPLE_BUNDLE_ID requires APPLE_PRODUCT_PLAN_MAP (JSON {"productId": durationDays}).',
    );
  }
  let parsed: unknown;
  try {
    parsed = JSON.parse(env.APPLE_PRODUCT_PLAN_MAP);
  } catch {
    throw new Error('APPLE_PRODUCT_PLAN_MAP must be valid JSON.');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('APPLE_PRODUCT_PLAN_MAP must be a JSON object.');
  }
  const productPlanMap: Record<string, number> = {};
  for (const [productId, days] of Object.entries(parsed)) {
    if (typeof days !== 'number' || !Number.isInteger(days) || days <= 0) {
      throw new Error(
        `APPLE_PRODUCT_PLAN_MAP["${productId}"] must be a positive integer (durationDays).`,
      );
    }
    productPlanMap[productId] = days;
  }
  const apiParts = [
    env.APPLE_IAP_KEY_ID,
    env.APPLE_IAP_ISSUER_ID,
    env.APPLE_IAP_PRIVATE_KEY,
  ];
  const apiSet = apiParts.filter(Boolean).length;
  if (apiSet !== 0 && apiSet !== 3) {
    throw new Error(
      'APPLE_IAP_KEY_ID, APPLE_IAP_ISSUER_ID and APPLE_IAP_PRIVATE_KEY must be set together.',
    );
  }
  return {
    bundleId: env.APPLE_BUNDLE_ID,
    appAppleId: env.APPLE_APP_APPLE_ID,
    productPlanMap,
    serverApi:
      apiSet === 3
        ? {
            keyId: env.APPLE_IAP_KEY_ID as string,
            issuerId: env.APPLE_IAP_ISSUER_ID as string,
            privateKey: (env.APPLE_IAP_PRIVATE_KEY as string).replace(
              /\\n/g,
              '\n',
            ),
          }
        : undefined,
  };
}

function assertTwilioConfig(env: z.infer<typeof envSchema>): void {
  if ((env.NOTIFICATION_PROVIDER ?? 'console') !== 'twilio') {
    return;
  }

  const missing: string[] = [];
  if (!env.TWILIO_ACCOUNT_SID) missing.push('TWILIO_ACCOUNT_SID');
  if (!env.TWILIO_AUTH_TOKEN) missing.push('TWILIO_AUTH_TOKEN');
  if (!env.TWILIO_PHONE_NUMBER) missing.push('TWILIO_PHONE_NUMBER');
  if (!env.WEBSITE_URL) missing.push('WEBSITE_URL');

  if (missing.length > 0) {
    throw new Error(
      `NOTIFICATION_PROVIDER=twilio requires: ${missing.join(', ')}. ` +
        'Set these environment variables or switch NOTIFICATION_PROVIDER to console.',
    );
  }
}

/**
 * All-or-nothing S3 credentials: if any required field is set, all must be set.
 * Empty set means storage is disabled (endpoints return 503).
 */
export function assertStorageConfig(env: z.infer<typeof envSchema>): boolean {
  const required = {
    S3_ENDPOINT: env.S3_ENDPOINT,
    S3_BUCKET: env.S3_BUCKET,
    S3_ACCESS_KEY_ID: env.S3_ACCESS_KEY_ID,
    S3_SECRET_ACCESS_KEY: env.S3_SECRET_ACCESS_KEY,
  } as const;

  const present = Object.entries(required).filter(([, value]) =>
    Boolean(value),
  );
  if (present.length === 0) {
    return false;
  }

  const missing = Object.entries(required)
    .filter(([, value]) => !value)
    .map(([key]) => key);

  if (missing.length > 0) {
    throw new Error(
      `Partial S3 configuration is invalid. Missing: ${missing.join(', ')}. ` +
        'Set all of S3_ENDPOINT, S3_BUCKET, S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY, ' +
        'or leave all empty to disable object storage.',
    );
  }

  return true;
}

export function loadAppConfig(): AppConfig {
  const result = envSchema.safeParse(process.env);

  if (!result.success) {
    const details = result.error.issues
      .map((issue) => `  - ${issue.path.join('.')}: ${issue.message}`)
      .join('\n');

    throw new Error(`Invalid environment configuration:\n${details}`);
  }

  const env = result.data;
  assertTwilioConfig(env);
  const storageConfigured = assertStorageConfig(env);

  return {
    appName: env.APP_NAME,
    version: env.APP_VERSION ?? process.env.npm_package_version ?? '0.0.0',
    host: env.HOST,
    port: env.PORT,
    apiPrefix: env.API_PREFIX,
    environment: env.NODE_ENV,
    logLevel: env.LOG_LEVEL,
    databaseUrl: env.DATABASE_URL,
    jwtSecret: env.JWT_SECRET,
    jwtRefreshSecret: env.JWT_REFRESH_SECRET,
    msg91AuthKey: env.MSG91_AUTH_KEY,
    gstverifyApiKey: env.GSTVERIFY_API_KEY,
    razorpayKeyId: env.RAZORPAY_KEY_ID,
    razorpayKeySecret: env.RAZORPAY_KEY_SECRET,
    razorpayWebhookSecret: env.RAZORPAY_WEBHOOK_SECRET,
    apple: resolveAppleConfig(env),
    // Dev login must never be reachable on a production deployment.
    enableDevLogin: env.ENABLE_DEV_LOGIN && env.NODE_ENV !== 'production',
    reviewLoginPhone: env.REVIEW_LOGIN_PHONE,
    reviewLoginOtp: env.REVIEW_LOGIN_OTP,
    corsOrigins:
      env.CORS_ORIGINS?.split(',')
        .map((origin) => origin.trim())
        .filter(Boolean) ?? [],
    websiteUrl: env.WEBSITE_URL ?? 'https://billingbaba.com',
    publicApiUrl:
      env.PUBLIC_API_URL ??
      'https://billing-baba-production-6b5e.up.railway.app',
    invitationExpiryHours: env.INVITATION_EXPIRY_HOURS,
    notificationProvider: env.NOTIFICATION_PROVIDER ?? 'console',
    twilioAccountSid: env.TWILIO_ACCOUNT_SID,
    twilioAuthToken: env.TWILIO_AUTH_TOKEN,
    twilioPhoneNumber: env.TWILIO_PHONE_NUMBER,
    twilioContentSidInvoiceNotification:
      env.TWILIO_CONTENT_SID_INVOICE_NOTIFICATION,
    twilioContentSidPaymentReminder: env.TWILIO_CONTENT_SID_PAYMENT_REMINDER,
    twilioContentSidTodoReminder: env.TWILIO_CONTENT_SID_TODO_REMINDER,
    twilioContentSidPaymentConfirmation:
      env.TWILIO_CONTENT_SID_PAYMENT_CONFIRMATION,
    twilioContentSidTransactionNotification:
      env.TWILIO_CONTENT_SID_TRANSACTION_NOTIFICATION,
    twilioContentSidBusinessInvitation:
      env.TWILIO_CONTENT_SID_BUSINESS_INVITATION,
    twilioContentSidPaymentLink: env.TWILIO_CONTENT_SID_PAYMENT_LINK,
    twilioContentSidRenewalReminder: env.TWILIO_CONTENT_SID_RENEWAL_REMINDER,
    invoiceShareExpiryDays: env.INVOICE_SHARE_EXPIRY_DAYS,
    notificationIdempotencyTtlHours: env.NOTIFICATION_IDEMPOTENCY_TTL_HOURS,
    whatsappAssistantMode: env.WHATSAPP_ASSISTANT_MODE ?? 'off',
    storageConfigured,
    s3Endpoint: env.S3_ENDPOINT,
    s3Bucket: env.S3_BUCKET,
    s3Region: env.S3_REGION ?? 'auto',
    s3AccessKeyId: env.S3_ACCESS_KEY_ID,
    s3SecretAccessKey: env.S3_SECRET_ACCESS_KEY,
    s3ForcePathStyle: env.S3_FORCE_PATH_STYLE,
    s3Ssl: env.S3_SSL,
    s3PublicBaseUrl: env.S3_PUBLIC_BASE_URL,
    s3PublicEndpoint: env.S3_PUBLIC_ENDPOINT,
    storageMaxFileBytes: env.STORAGE_MAX_FILE_BYTES,
    storageUploadUrlTtlSeconds: env.STORAGE_UPLOAD_URL_TTL_SECONDS,
    storageDownloadUrlTtlSeconds: env.STORAGE_DOWNLOAD_URL_TTL_SECONDS,
    enforceAccountLicense: env.ENFORCE_ACCOUNT_LICENSE ?? true,
    admin: env.ADMIN_JWT_SECRET
      ? {
          jwtSecret: env.ADMIN_JWT_SECRET,
          email:
            env.RESEND_API_KEY && env.EMAIL_FROM && env.ADMIN_PANEL_URL
              ? {
                  resendApiKey: env.RESEND_API_KEY,
                  from: env.EMAIL_FROM,
                  panelUrl: env.ADMIN_PANEL_URL.replace(/\/$/, ''),
                }
              : null,
        }
      : null,
    licenceSigning: parseLicenceSigningEnv(process.env),
    integration: loadIntegrationConfig(process.env),
  };
}
