CREATE TABLE IF NOT EXISTS "referral_codes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"account_id" uuid NOT NULL REFERENCES "accounts"("id"),
	"code" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_referral_codes_account" ON "referral_codes" ("account_id");--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_referral_codes_code" ON "referral_codes" ("code");--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "referrals" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"referrer_account_id" uuid NOT NULL REFERENCES "accounts"("id"),
	"referee_account_id" uuid NOT NULL REFERENCES "accounts"("id"),
	"code_used" text NOT NULL,
	"status" text DEFAULT 'signed_up' NOT NULL,
	"reward_days" integer DEFAULT 0 NOT NULL,
	"reward_state" text DEFAULT 'none' NOT NULL,
	"reward_payment_id" uuid,
	"signed_up_at" timestamp with time zone DEFAULT now() NOT NULL,
	"purchased_at" timestamp with time zone,
	"rewarded_at" timestamp with time zone,
	"applied_at" timestamp with time zone,
	CONSTRAINT "ck_referrals_not_self" CHECK ("referrer_account_id" <> "referee_account_id")
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_referrals_referee" ON "referrals" ("referee_account_id");--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_referrals_reward_payment" ON "referrals" ("reward_payment_id") WHERE "reward_payment_id" IS NOT NULL;--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_referrals_referrer" ON "referrals" ("referrer_account_id","signed_up_at");--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "referral_settings" (
	"id" text PRIMARY KEY DEFAULT 'default' NOT NULL,
	"enabled" boolean DEFAULT true NOT NULL,
	"reward_days" integer DEFAULT 30 NOT NULL,
	"max_total_reward_days" integer,
	"apply_window_days" integer DEFAULT 14 NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
INSERT INTO "referral_settings" ("id") VALUES ('default') ON CONFLICT ("id") DO NOTHING;
