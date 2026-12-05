-- Billing Baba Drive: files the owner sends on WhatsApp (server-only table; bytes live in S3 via media_assets).
CREATE TABLE IF NOT EXISTS "drive_files" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "account_id" uuid NOT NULL,
  "business_id" uuid NOT NULL,
  "asset_id" uuid,
  "storage_key" text NOT NULL,
  "title" text NOT NULL,
  "category" text NOT NULL DEFAULT 'other',
  "summary" text NOT NULL DEFAULT '',
  "keywords" text NOT NULL DEFAULT '',
  "extracted_text" text NOT NULL DEFAULT '',
  "original_name" text,
  "mime_type" text NOT NULL,
  "file_size" bigint NOT NULL,
  "status" text NOT NULL DEFAULT 'uploading',
  "doc_date" date,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "deleted_at" timestamp with time zone,
  CONSTRAINT "drive_files_size_positive" CHECK ("file_size" > 0)
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_drive_files_account_live" ON "drive_files" ("account_id") WHERE "deleted_at" IS NULL;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_drive_files_business_created" ON "drive_files" ("business_id", "created_at" DESC) WHERE "deleted_at" IS NULL;
