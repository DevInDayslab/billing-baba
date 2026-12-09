-- Short-lived links that stand for a long signed storage URL (readable file names on WhatsApp).
CREATE TABLE IF NOT EXISTS "file_links" (
  "id" text PRIMARY KEY NOT NULL,
  "url" text NOT NULL,
  "expires_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_file_links_expires" ON "file_links" ("expires_at");
