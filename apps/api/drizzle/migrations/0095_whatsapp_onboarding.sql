-- Billing Baba AI: WhatsApp onboarding conversation state (server-only table).
CREATE TABLE IF NOT EXISTS "wa_onboarding" (
  "phone_e164" text PRIMARY KEY NOT NULL,
  "state" text NOT NULL,
  "data" jsonb DEFAULT '{}'::jsonb NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
