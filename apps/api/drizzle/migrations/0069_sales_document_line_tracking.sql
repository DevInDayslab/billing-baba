ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "serial_no" text;
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "batch_no" text;
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "model_no" text;
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "exp_date" text;
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "mfg_date" text;
ALTER TABLE "sales_document_lines" ADD COLUMN IF NOT EXISTS "size" text;
