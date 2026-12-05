ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "provider" text DEFAULT 'razorpay' NOT NULL;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "provider_subscription_id" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "provider_product_id" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "provider_status" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "auto_renew" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "environment" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "last_verified_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "cancelled_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "refunded_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "grace_expires_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "period_expires_at" timestamp with time zone;--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_subscriptions_provider_subscription" ON "subscriptions" ("provider","provider_subscription_id") WHERE "provider_subscription_id" IS NOT NULL;--> statement-breakpoint
ALTER TABLE "subscription_payments" ALTER COLUMN "razorpay_order_id" DROP NOT NULL;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "provider" text DEFAULT 'razorpay' NOT NULL;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "provider_transaction_id" text;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "product_id" text;--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "environment" text;--> statement-breakpoint
DROP INDEX IF EXISTS "uq_subscription_payments_razorpay_order_id";--> statement-breakpoint
CREATE UNIQUE INDEX "uq_subscription_payments_razorpay_order_id" ON "subscription_payments" ("razorpay_order_id") WHERE "razorpay_order_id" IS NOT NULL;--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_subscription_payments_provider_transaction" ON "subscription_payments" ("provider","provider_transaction_id") WHERE "provider_transaction_id" IS NOT NULL;--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "subscription_provider_events" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"provider" text NOT NULL,
	"event_id" text NOT NULL,
	"event_type" text NOT NULL,
	"subtype" text,
	"original_transaction_id" text,
	"environment" text,
	"payload" jsonb,
	"outcome" text,
	"received_at" timestamp with time zone DEFAULT now() NOT NULL,
	"processed_at" timestamp with time zone
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_subscription_provider_events_event" ON "subscription_provider_events" ("provider","event_id");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_subscription_provider_events_original" ON "subscription_provider_events" ("original_transaction_id");
