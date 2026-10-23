DO $$ BEGIN
 CREATE TYPE "public"."party_relationship_status" AS ENUM('good', 'risky', 'regular');
EXCEPTION
 WHEN duplicate_object THEN null;
END $$;
--> statement-breakpoint
ALTER TABLE "parties" ADD COLUMN IF NOT EXISTS "party_status" "party_relationship_status" DEFAULT 'regular' NOT NULL;
