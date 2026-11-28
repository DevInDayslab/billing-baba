-- Repair: some environments recorded 0066 as applied but only ran client_preferences SQL.
ALTER TABLE "businesses" ADD COLUMN IF NOT EXISTS "account_books_beginning_date" date;

UPDATE "businesses"
SET "account_books_beginning_date" = ("created_at" AT TIME ZONE 'Asia/Kolkata')::date
WHERE "account_books_beginning_date" IS NULL;
