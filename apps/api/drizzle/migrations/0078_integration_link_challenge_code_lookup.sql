ALTER TABLE "integration_link_challenges"
ADD COLUMN IF NOT EXISTS "code_lookup_hash" text;

CREATE INDEX IF NOT EXISTS "idx_integration_link_challenges_code_lookup_active"
ON "integration_link_challenges" ("code_lookup_hash")
WHERE "consumed_at" IS NULL
  AND "invalidated_at" IS NULL;
