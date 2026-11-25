-- Master catalogue: automatic sync of vendor-created products.
ALTER TABLE "library_items" ADD COLUMN IF NOT EXISTS "barcode" text;
--> statement-breakpoint
ALTER TABLE "library_items"
  ADD COLUMN IF NOT EXISTS "source" text DEFAULT 'seed' NOT NULL;
--> statement-breakpoint
-- Duplicate-matching key: case, spacing and common punctuation are ignored.
-- Dots are kept so "1.5kg" and "15kg" stay different.
CREATE OR REPLACE FUNCTION "library_name_key"(value text) RETURNS text
  LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
  AS $$ SELECT regexp_replace(lower(value), '[][(){}[:space:],_/&''"-]+', '', 'g') $$;
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_library_items_name_key"
  ON "library_items" ("library_name_key"("name"));
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_library_items_barcode"
  ON "library_items" ("barcode") WHERE "barcode" IS NOT NULL;
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "library_item_sync" (
  "item_id" uuid PRIMARY KEY NOT NULL
    REFERENCES "items" ("id") ON DELETE CASCADE,
  "status" text DEFAULT 'pending' NOT NULL,
  "library_item_id" uuid REFERENCES "library_items" ("id") ON DELETE SET NULL,
  "attempts" integer DEFAULT 0 NOT NULL,
  "next_attempt_at" timestamp with time zone DEFAULT now() NOT NULL,
  "last_error" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_library_item_sync_pending"
  ON "library_item_sync" ("next_attempt_at") WHERE "status" = 'pending';
--> statement-breakpoint
-- Only products added from now on are synced.
INSERT INTO "library_item_sync" ("item_id", "status")
SELECT "id", 'pre_existing' FROM "items"
ON CONFLICT ("item_id") DO NOTHING;
