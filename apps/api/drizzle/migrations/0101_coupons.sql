CREATE TABLE IF NOT EXISTS "coupons" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"code" text NOT NULL,
	"description" text,
	"discount_type" text DEFAULT 'percent' NOT NULL,
	"discount_value" numeric(18,4) NOT NULL,
	"max_discount_amount" numeric(18,4),
	"is_active" boolean DEFAULT true NOT NULL,
	"valid_from" timestamp with time zone,
	"valid_to" timestamp with time zone,
	"usage_limit" integer,
	"per_account_limit" integer DEFAULT 1,
	"applicable_plan_ids" uuid[] DEFAULT '{}'::uuid[] NOT NULL,
	"created_by_admin_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "ck_coupons_percent_range" CHECK ("discount_value" > 0 AND "discount_value" < 100),
	CONSTRAINT "ck_coupons_discount_type" CHECK ("discount_type" = 'percent')
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_coupons_code_upper" ON "coupons" (upper("code"));--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "coupon_redemptions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"coupon_id" uuid NOT NULL REFERENCES "coupons"("id"),
	"account_id" uuid REFERENCES "accounts"("id"),
	"payment_id" uuid NOT NULL REFERENCES "subscription_payments"("id"),
	"subscription_id" uuid REFERENCES "subscriptions"("id"),
	"original_amount" numeric(18,4) NOT NULL,
	"discount_amount" numeric(18,4) NOT NULL,
	"final_amount" numeric(18,4) NOT NULL,
	"redeemed_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_coupon_redemptions_payment" ON "coupon_redemptions" ("payment_id");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_coupon_redemptions_coupon" ON "coupon_redemptions" ("coupon_id");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_coupon_redemptions_account_coupon" ON "coupon_redemptions" ("account_id","coupon_id");--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "coupon_id" uuid;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "coupon_code" text;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "original_amount" numeric(18,4);--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "discount_amount" numeric(18,4);--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_subscription_payments_coupon" ON "subscription_payments" ("coupon_id");
