CREATE TYPE "public"."integration_provider" AS ENUM('nazdikwala');
--> statement-breakpoint
CREATE TYPE "public"."integration_status" AS ENUM('pending', 'connected', 'disconnected');
--> statement-breakpoint
CREATE TYPE "public"."integration_credential_status" AS ENUM('active', 'rotating', 'revoked');
--> statement-breakpoint
CREATE TYPE "public"."integration_audit_actor" AS ENUM('user_jwt', 'platform_hmac', 'partner_hmac', 'system');
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "business_integrations" (
	"integration_id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"provider" "integration_provider" NOT NULL,
	"status" "integration_status" DEFAULT 'pending' NOT NULL,
	"nazdikwala_vendor_id" uuid,
	"settings" jsonb DEFAULT '{}'::jsonb NOT NULL,
	"last_event_at" timestamp with time zone,
	"last_error" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "business_integrations" ADD CONSTRAINT "business_integrations_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_business_integrations_business_provider" ON "business_integrations" USING btree ("business_id","provider");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_business_integrations_business_id" ON "business_integrations" USING btree ("business_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_business_integrations_vendor_id" ON "business_integrations" USING btree ("nazdikwala_vendor_id");
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_business_integrations_vendor_connected" ON "business_integrations" USING btree ("nazdikwala_vendor_id") WHERE "status" = 'connected' AND "nazdikwala_vendor_id" IS NOT NULL;
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_link_challenges" (
	"link_challenge_id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"integration_id" uuid NOT NULL,
	"code_hash" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"consumed_at" timestamp with time zone,
	"invalidated_at" timestamp with time zone,
	"verification_attempt_count" integer DEFAULT 0 NOT NULL,
	"max_attempts" integer DEFAULT 5 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_link_challenges" ADD CONSTRAINT "integration_link_challenges_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_link_challenges" ADD CONSTRAINT "integration_link_challenges_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_link_challenges_business" ON "integration_link_challenges" USING btree ("business_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_link_challenges_integration" ON "integration_link_challenges" USING btree ("integration_id");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_authorization_codes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL,
	"integration_id" uuid NOT NULL,
	"nazdikwala_vendor_id" uuid NOT NULL,
	"link_challenge_id" uuid NOT NULL,
	"code_hash" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"consumed_at" timestamp with time zone,
	"invalidation_reason" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_authorization_codes" ADD CONSTRAINT "integration_authorization_codes_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_authorization_codes" ADD CONSTRAINT "integration_authorization_codes_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_authorization_codes" ADD CONSTRAINT "integration_authorization_codes_link_challenge_id_integration_link_challenges_link_challenge_id_fk" FOREIGN KEY ("link_challenge_id") REFERENCES "public"."integration_link_challenges"("link_challenge_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_auth_codes_integration" ON "integration_authorization_codes" USING btree ("integration_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_auth_codes_pending" ON "integration_authorization_codes" USING btree ("integration_id","consumed_at");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_partner_credentials" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"integration_id" uuid NOT NULL,
	"secret_ciphertext" text NOT NULL,
	"key_version" integer DEFAULT 1 NOT NULL,
	"status" "integration_credential_status" DEFAULT 'active' NOT NULL,
	"grace_expires_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"revoked_at" timestamp with time zone
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_partner_credentials" ADD CONSTRAINT "integration_partner_credentials_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_partner_creds_integration" ON "integration_partner_credentials" USING btree ("integration_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_partner_creds_status" ON "integration_partner_credentials" USING btree ("integration_id","status");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_request_nonces" (
	"integration_id" uuid NOT NULL,
	"nonce" uuid NOT NULL,
	"seen_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_request_nonces" ADD CONSTRAINT "integration_request_nonces_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_integration_request_nonces" ON "integration_request_nonces" USING btree ("integration_id","nonce");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_idempotency_keys" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"scope" text NOT NULL,
	"business_id" uuid,
	"integration_id" uuid,
	"idempotency_key" text NOT NULL,
	"request_hash" text NOT NULL,
	"response_json" jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_idempotency_keys" ADD CONSTRAINT "integration_idempotency_keys_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_idempotency_keys" ADD CONSTRAINT "integration_idempotency_keys_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_integration_idempotency_scope_key" ON "integration_idempotency_keys" USING btree ("scope","idempotency_key");
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "integration_audit_events" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"integration_id" uuid,
	"business_id" uuid NOT NULL,
	"event_type" text NOT NULL,
	"actor" "integration_audit_actor" NOT NULL,
	"account_id" uuid,
	"correlation_id" text,
	"metadata" jsonb DEFAULT '{}'::jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_audit_events" ADD CONSTRAINT "integration_audit_events_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "integration_audit_events" ADD CONSTRAINT "integration_audit_events_business_id_businesses_id_fk" FOREIGN KEY ("business_id") REFERENCES "public"."businesses"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_audit_integration" ON "integration_audit_events" USING btree ("integration_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_integration_audit_business" ON "integration_audit_events" USING btree ("business_id");
