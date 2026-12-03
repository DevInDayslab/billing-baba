-- Billing Baba AI: prepared actions that wait for the owner's confirmation (server-only table).
CREATE TABLE IF NOT EXISTS "ai_pending_actions" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "phone_e164" text NOT NULL,
  "account_id" uuid NOT NULL,
  "business_id" uuid NOT NULL,
  "kind" text NOT NULL,
  "payload" jsonb NOT NULL,
  "preview_text" text NOT NULL,
  "status" text DEFAULT 'pending' NOT NULL,
  "result" jsonb,
  "error" text,
  "expires_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_ai_pending_phone_status" ON "ai_pending_actions" ("phone_e164", "status");
