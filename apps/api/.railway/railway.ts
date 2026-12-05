import { defineRailway, github, preserve, project, service } from 'railway/iac';

// This repo owns only billing-baba-api in the billing-baba Railway project.
export const partial = 'billing-baba-api';

export default defineRailway(() => {
  const billingBabaApi = service('billing-baba-api', {
    source: github('DevInDayslab/billing-baba', {
      branch: 'develop',
      checkSuites: false,
      rootDirectory: '/apps/api',
    }),
    healthcheck: '/api/v1/health',
    preDeploy: 'bun src/db/migrate.ts',
    deploy: { preDeployTimeoutSeconds: 300, sleepApplication: true },
    networking: { privateNetworkEndpoint: 'billing-baba' },
    env: {
      API_PREFIX: preserve(),
      APP_NAME: preserve(),
      CORS_ORIGINS: preserve(),
      DATABASE_URL: preserve(),
      DEV_OTP: preserve(),
      DEV_PHONE: preserve(),
      ENABLE_DEV_LOGIN: preserve(),
      ENABLE_MOCK_PURCHASE_PARSE: preserve(),
      ENFORCE_ACCOUNT_LICENSE: preserve(),
      GEMINI_API_KEY: preserve(),
      GSTVERIFY_API_KEY: preserve(),
      HOST: preserve(),
      INTEGRATION_SECRET_ENCRYPTION_KEY: preserve(),
      INTEGRATION_PLATFORM_SECRET: preserve(),
      INVITATION_EXPIRY_DAYS: preserve(),
      INVITATION_EXPIRY_HOURS: preserve(),
      INVOICE_SHARE_EXPIRY_DAYS: preserve(),
      JWT_REFRESH_SECRET: preserve(),
      JWT_SECRET: preserve(),
      LOG_LEVEL: preserve(),
      MSG91_AUTH_KEY: preserve(),
      NAZDIKWALA_API_BASE_URL: preserve(),
      NAZDIKWALA_INTEGRATION_PLATFORM_SECRET: preserve(), // deprecated; migrate to INTEGRATION_PLATFORM_SECRET
      NODE_ENV: preserve(),
      NOTIFICATION_IDEMPOTENCY_TTL_HOURS: preserve(),
      NOTIFICATION_PROVIDER: preserve(),
      PORT: preserve(),
      PUBLIC_API_URL: preserve(),
      RAZORPAY_KEY_ID: preserve(),
      RAZORPAY_KEY_SECRET: preserve(),
      RAILPACK_DEPLOY_APT_PACKAGES: preserve(),
      S3_ACCESS_KEY_ID: preserve(),
      S3_BUCKET: preserve(),
      S3_ENDPOINT: preserve(),
      S3_FORCE_PATH_STYLE: preserve(),
      S3_PUBLIC_BASE_URL: preserve(),
      S3_PUBLIC_ENDPOINT: preserve(),
      S3_REGION: preserve(),
      S3_SECRET_ACCESS_KEY: preserve(),
      S3_SSL: preserve(),
      TWILIO_ACCOUNT_SID: preserve(),
      WHATSAPP_ASSISTANT_MODE: preserve(),
      TWILIO_AUTH_TOKEN: preserve(),
      TWILIO_CONTENT_SID_INVOICE_NOTIFICATION: preserve(),
      TWILIO_CONTENT_SID_PAYMENT_CONFIRMATION: preserve(),
      TWILIO_CONTENT_SID_PAYMENT_REMINDER: preserve(),
      TWILIO_CONTENT_SID_TODO_REMINDER: preserve(),
      TWILIO_CONTENT_SID_TRANSACTION_NOTIFICATION: preserve(),
      TWILIO_CONTENT_SID_BUSINESS_INVITATION: preserve(),
      TWILIO_CONTENT_SID_PAYMENT_LINK: preserve(),
      TWILIO_CONTENT_SID_INVOICE_RECEIPT: preserve(),
      TWILIO_PHONE_NUMBER: preserve(),
      WEBSITE_URL: preserve(),
    },
  });

  return project('billing-baba', {
    resources: [billingBabaApi],
  });
});
