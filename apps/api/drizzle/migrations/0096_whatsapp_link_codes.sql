-- Billing Baba AI: one-time codes to link an additional WhatsApp number (server-only table).
CREATE TABLE IF NOT EXISTS "wa_link_codes" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "account_id" uuid NOT NULL REFERENCES "accounts" ("id"),
  "code_hash" text NOT NULL,
  "expires_at" timestamp with time zone NOT NULL,
  "used_at" timestamp with time zone,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_link_codes_account" ON "wa_link_codes" ("account_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_link_codes_hash" ON "wa_link_codes" ("code_hash");
