-- Legacy accounts sometimes stored a truncated phone (e.g. 9198765432) while the
-- profile name holds the real 10-digit mobile (9876543210). OTP login then
-- created a second empty account under the canonical phone (919876543210).

DELETE FROM "refresh_tokens" AS rt
USING "accounts" AS empty, "accounts" AS legacy
WHERE rt."account_id" = empty."id"
  AND empty."name" IS NOT NULL
  AND empty."name" = legacy."name"
  AND empty."id" <> legacy."id"
  AND empty."name" ~ '^\d{10}$'
  AND NOT EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = empty."id"
  )
  AND EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = legacy."id"
  );
--> statement-breakpoint
DELETE FROM "device_trust_tokens" AS dt
USING "accounts" AS empty, "accounts" AS legacy
WHERE dt."account_id" = empty."id"
  AND empty."name" IS NOT NULL
  AND empty."name" = legacy."name"
  AND empty."id" <> legacy."id"
  AND empty."name" ~ '^\d{10}$'
  AND NOT EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = empty."id"
  )
  AND EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = legacy."id"
  );
--> statement-breakpoint
DELETE FROM "accounts" AS empty
USING "accounts" AS legacy
WHERE empty."name" IS NOT NULL
  AND empty."name" = legacy."name"
  AND empty."id" <> legacy."id"
  AND empty."name" ~ '^\d{10}$'
  AND NOT EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = empty."id"
  )
  AND EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = legacy."id"
  );
--> statement-breakpoint
UPDATE "accounts" AS a
SET
  "phone" = '91' || a."name",
  "updated_at" = NOW()
WHERE a."name" ~ '^\d{10}$'
  AND a."phone" IS DISTINCT FROM ('91' || a."name")
  AND EXISTS (
    SELECT 1 FROM "users" AS u WHERE u."account_id" = a."id"
  );
