-- Immediate-cancel: accounts marked cancelled while still on a paid plan (legacy behavior).
UPDATE "accounts"
SET
  "current_plan" = 'no_plan',
  "plan_expires_at" = NULL,
  "plan_status" = 'active'
WHERE "plan_status" = 'cancelled'
  AND "current_plan" <> 'no_plan';
--> statement-breakpoint
UPDATE "businesses" AS b
SET
  "current_plan" = 'no_plan',
  "plan_expires_at" = NULL,
  "plan_status" = 'active'
FROM "users" AS u
WHERE u."business_id" = b."id"
  AND u."role" = 'owner'
  AND u."is_deleted" = false
  AND b."plan_status" = 'cancelled'
  AND b."current_plan" <> 'no_plan';
