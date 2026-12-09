CREATE TABLE IF NOT EXISTS "renewal_reminder_settings" (
	"id" text PRIMARY KEY DEFAULT 'default' NOT NULL,
	"enabled" boolean DEFAULT false NOT NULL,
	"days_before" integer[] DEFAULT '{7,3,1}' NOT NULL,
	"send_from_hour" integer DEFAULT 10 NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
