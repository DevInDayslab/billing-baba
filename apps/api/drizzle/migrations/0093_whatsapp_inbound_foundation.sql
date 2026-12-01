-- Billing Baba AI: inbound WhatsApp messages and the work queue (server-only tables).
CREATE TABLE IF NOT EXISTS "wa_messages" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "provider_message_id" text NOT NULL,
  "direction" text NOT NULL,
  "phone_e164" text NOT NULL,
  "body" text,
  "num_media" integer DEFAULT 0 NOT NULL,
  "media_json" jsonb,
  "status" text DEFAULT 'received' NOT NULL,
  "error_code" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_wa_messages_provider_message_id"
  ON "wa_messages" ("provider_message_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_messages_phone_created"
  ON "wa_messages" ("phone_e164", "created_at");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "wa_jobs" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "kind" text DEFAULT 'inbound_message' NOT NULL,
  "message_id" uuid NOT NULL REFERENCES "wa_messages" ("id") ON DELETE CASCADE,
  "phone_e164" text NOT NULL,
  "status" text DEFAULT 'pending' NOT NULL,
  "attempts" integer DEFAULT 0 NOT NULL,
  "run_at" timestamp with time zone DEFAULT now() NOT NULL,
  "locked_at" timestamp with time zone,
  "last_error" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_jobs_claim" ON "wa_jobs" ("status", "run_at");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_jobs_phone" ON "wa_jobs" ("phone_e164", "status");
