CREATE TABLE IF NOT EXISTS "party_reminder_schedules" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "business_id" uuid NOT NULL REFERENCES "businesses"("id") ON DELETE CASCADE,
  "party_id" uuid NOT NULL REFERENCES "parties"("id") ON DELETE CASCADE,
  "frequency" text NOT NULL,
  "custom_interval_days" integer,
  "next_reminder_at" timestamp with time zone NOT NULL,
  "send_copy_to_myself" boolean DEFAULT false NOT NULL,
  "owner_copy_notified_at" timestamp with time zone,
  "created_by_account_id" uuid REFERENCES "accounts"("id"),
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_party_reminder_schedules_business_party"
  ON "party_reminder_schedules" ("business_id", "party_id");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_party_reminder_schedules_due"
  ON "party_reminder_schedules" ("next_reminder_at");