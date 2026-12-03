-- Billing Baba AI: WhatsApp number <-> account identities (auto-linked by phone) (server-only tables).
CREATE TABLE IF NOT EXISTS "wa_identities" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "phone_e164" text NOT NULL,
  "account_id" uuid NOT NULL REFERENCES "accounts" ("id"),
  "status" text DEFAULT 'active' NOT NULL,
  "active_business_id" uuid,
  "linked_at" timestamp with time zone DEFAULT now() NOT NULL,
  "revoked_at" timestamp with time zone,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_wa_identities_active_phone"
  ON "wa_identities" ("phone_e164") WHERE "status" = 'active';
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_wa_identities_account" ON "wa_identities" ("account_id");
