-- Expiry tracking: batch/expiry on purchase lines, batch allocation JSON on sale lines.
ALTER TABLE "purchase_document_lines" ADD COLUMN IF NOT EXISTS "batch_no" text;
--> statement-breakpoint
ALTER TABLE "purchase_document_lines" ADD COLUMN IF NOT EXISTS "exp_date" text;
--> statement-breakpoint
ALTER TABLE "purchase_document_lines" ADD COLUMN IF NOT EXISTS "mfg_date" text;
--> statement-breakpoint
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "batch_allocations" text;
