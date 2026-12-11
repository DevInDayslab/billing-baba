-- Refresh-token hashes of deleted accounts, so other signed-in devices are told the account was deleted
-- (ACCOUNT_DELETED) rather than getting a generic invalid-token error. Only SHA-256 hashes are stored, with no
-- link to a person; each row is removed once the token it records would have expired.
CREATE TABLE IF NOT EXISTS "deleted_account_sessions" (
	"token_hash" text PRIMARY KEY NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"deleted_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_deleted_account_sessions_expires" ON "deleted_account_sessions" ("expires_at");
