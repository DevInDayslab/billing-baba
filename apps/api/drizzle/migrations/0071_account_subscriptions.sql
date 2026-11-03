ALTER TABLE "accounts" ADD COLUMN IF NOT EXISTS "current_plan" "subscription_plan" DEFAULT 'no_plan' NOT NULL;
--> statement-breakpoint
ALTER TABLE "accounts" ADD COLUMN IF NOT EXISTS "plan_status" "subscription_status" DEFAULT 'active' NOT NULL;
--> statement-breakpoint
ALTER TABLE "accounts" ADD COLUMN IF NOT EXISTS "plan_expires_at" timestamp with time zone;
--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "account_id" uuid;
--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "account_id" uuid;
--> statement-breakpoint
ALTER TABLE "subscription_history" ADD COLUMN IF NOT EXISTS "account_id" uuid;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "subscription_payments" ADD CONSTRAINT "subscription_payments_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
DO $$ BEGIN
 ALTER TABLE "subscription_history" ADD CONSTRAINT "subscription_history_account_id_accounts_id_fk" FOREIGN KEY ("account_id") REFERENCES "public"."accounts"("id") ON DELETE no action ON UPDATE no action;
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
UPDATE "subscriptions" AS s
SET "account_id" = u."account_id"
FROM "users" AS u
WHERE s."account_id" IS NULL
  AND u."business_id" = s."business_id"
  AND u."role" = 'owner'
  AND u."is_deleted" = false;
--> statement-breakpoint
UPDATE "subscription_payments" AS p
SET "account_id" = u."account_id"
FROM "users" AS u
WHERE p."account_id" IS NULL
  AND u."business_id" = p."business_id"
  AND u."role" = 'owner'
  AND u."is_deleted" = false;
--> statement-breakpoint
UPDATE "subscription_history" AS h
SET "account_id" = u."account_id"
FROM "users" AS u
WHERE h."account_id" IS NULL
  AND u."business_id" = h."business_id"
  AND u."role" = 'owner'
  AND u."is_deleted" = false;
--> statement-breakpoint
DROP INDEX IF EXISTS "uq_subscription_plans_plan";
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_subscription_plans_plan_duration" ON "subscription_plans" USING btree ("plan","duration_days");
--> statement-breakpoint
UPDATE "subscription_plans" SET "is_active" = false WHERE "plan" IN ('gold', 'platinum');
--> statement-breakpoint
UPDATE "accounts" AS a
SET
  "current_plan" = ranked."plan",
  "plan_status" = 'active',
  "plan_expires_at" = ranked."expires_at"
FROM (
  SELECT DISTINCT ON (u."account_id")
    u."account_id",
    s."plan",
    s."expires_at"
  FROM "subscriptions" AS s
  INNER JOIN "users" AS u ON u."business_id" = s."business_id"
    AND u."role" = 'owner'
    AND u."is_deleted" = false
  WHERE s."status" = 'active'
    AND s."expires_at" IS NOT NULL
    AND s."expires_at" > now()
  ORDER BY u."account_id", s."expires_at" DESC
) AS ranked
WHERE a."id" = ranked."account_id";
--> statement-breakpoint
UPDATE "businesses" AS b
SET
  "current_plan" = a."current_plan",
  "plan_status" = a."plan_status",
  "plan_expires_at" = a."plan_expires_at"
FROM "users" AS u
INNER JOIN "accounts" AS a ON a."id" = u."account_id"
WHERE b."id" = u."business_id"
  AND u."role" = 'owner'
  AND u."is_deleted" = false
  AND a."current_plan" <> 'no_plan'
  AND a."plan_expires_at" IS NOT NULL
  AND a."plan_expires_at" > now();
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_subscriptions_account_status" ON "subscriptions" USING btree ("account_id","status");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_subscription_payments_account_id" ON "subscription_payments" USING btree ("account_id");
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_subscription_history_account_id" ON "subscription_history" USING btree ("account_id","created_at");
--> statement-breakpoint
ALTER TABLE "subscriptions" ALTER COLUMN "business_id" DROP NOT NULL;
--> statement-breakpoint
ALTER TABLE "subscription_payments" ALTER COLUMN "business_id" DROP NOT NULL;
--> statement-breakpoint
ALTER TABLE "subscription_history" ALTER COLUMN "business_id" DROP NOT NULL;
--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN IF NOT EXISTS "plan_catalog_id" uuid;
--> statement-breakpoint
ALTER TABLE "subscription_payments" ADD COLUMN IF NOT EXISTS "plan_catalog_id" uuid;
