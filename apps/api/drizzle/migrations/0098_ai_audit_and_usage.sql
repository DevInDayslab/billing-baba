-- Billing Baba AI: tool audit log and per-day model usage (server-only tables).
CREATE TABLE IF NOT EXISTS "ai_audit_log" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "account_id" uuid NOT NULL,
  "business_id" uuid NOT NULL,
  "tool" text NOT NULL,
  "ok" boolean NOT NULL,
  "error_code" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_ai_audit_account_created" ON "ai_audit_log" ("account_id", "created_at");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "ai_usage" (
  "account_id" uuid NOT NULL,
  "day" date NOT NULL,
  "turns" integer DEFAULT 0 NOT NULL,
  "llm_calls" integer DEFAULT 0 NOT NULL,
  "input_tokens" integer DEFAULT 0 NOT NULL,
  "output_tokens" integer DEFAULT 0 NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT "ai_usage_pkey" PRIMARY KEY ("account_id", "day")
);
