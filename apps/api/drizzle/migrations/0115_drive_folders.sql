-- Billing Baba Drive: folders, starring and Trash.
CREATE TABLE IF NOT EXISTS "drive_folders" (
  "id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
  "account_id" uuid NOT NULL,
  "business_id" uuid NOT NULL,
  "parent_id" uuid,
  "name" text NOT NULL,
  "color" text,
  "starred" boolean NOT NULL DEFAULT false,
  "system_key" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "trashed_at" timestamp with time zone,
  "trash_root_id" uuid
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_drive_folders_business" ON "drive_folders" ("business_id", "account_id");
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_drive_folders_system" ON "drive_folders" ("business_id", "system_key") WHERE "system_key" IS NOT NULL AND "trashed_at" IS NULL;
--> statement-breakpoint
ALTER TABLE "drive_files" ADD COLUMN IF NOT EXISTS "folder_id" uuid;
--> statement-breakpoint
ALTER TABLE "drive_files" ADD COLUMN IF NOT EXISTS "starred" boolean NOT NULL DEFAULT false;
--> statement-breakpoint
ALTER TABLE "drive_files" ADD COLUMN IF NOT EXISTS "updated_at" timestamp with time zone;
--> statement-breakpoint
UPDATE "drive_files" SET "updated_at" = "created_at" WHERE "updated_at" IS NULL;
--> statement-breakpoint
ALTER TABLE "drive_files" ALTER COLUMN "updated_at" SET DEFAULT now();
--> statement-breakpoint
ALTER TABLE "drive_files" ALTER COLUMN "updated_at" SET NOT NULL;
--> statement-breakpoint
ALTER TABLE "drive_files" ADD COLUMN IF NOT EXISTS "trashed_at" timestamp with time zone;
--> statement-breakpoint
ALTER TABLE "drive_files" ADD COLUMN IF NOT EXISTS "trash_root_id" uuid;
