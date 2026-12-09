CREATE TABLE IF NOT EXISTS "admin_roles" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"key" text NOT NULL,
	"name" text NOT NULL,
	"description" text,
	"permissions" text[] DEFAULT '{}'::text[] NOT NULL,
	"is_system" boolean DEFAULT false NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_admin_roles_key" ON "admin_roles" ("key");--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "admin_users" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"email" text NOT NULL,
	"name" text NOT NULL,
	"password_hash" text NOT NULL,
	"role_id" uuid NOT NULL REFERENCES "admin_roles"("id"),
	"is_active" boolean DEFAULT true NOT NULL,
	"must_change_password" boolean DEFAULT false NOT NULL,
	"totp_secret_enc" text,
	"totp_enabled_at" timestamp with time zone,
	"totp_last_step" integer,
	"failed_login_count" integer DEFAULT 0 NOT NULL,
	"locked_until" timestamp with time zone,
	"last_login_at" timestamp with time zone,
	"token_version" integer DEFAULT 0 NOT NULL,
	"created_by" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_admin_users_email" ON "admin_users" ("email");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_admin_users_role_id" ON "admin_users" ("role_id");--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "admin_audit_logs" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"admin_user_id" uuid,
	"admin_email" text,
	"action" text NOT NULL,
	"resource_type" text,
	"resource_id" text,
	"summary" text NOT NULL,
	"before" jsonb,
	"after" jsonb,
	"ip" text,
	"user_agent" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_admin_audit_logs_created_at" ON "admin_audit_logs" ("created_at");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_admin_audit_logs_admin" ON "admin_audit_logs" ("admin_user_id","created_at");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_admin_audit_logs_resource" ON "admin_audit_logs" ("resource_type","resource_id");--> statement-breakpoint
INSERT INTO "admin_roles" ("key","name","description","permissions","is_system") VALUES
 ('super_admin','Super admin','Full access, including admin users and roles.','{}',true),
 ('support','Support','Look up accounts and licences; extend licences for customers.','{dashboard.view,accounts.view,subscriptions.view,licences.view,licences.extend}',true),
 ('sales_marketing','Sales & marketing','Run coupons and view growth numbers.','{dashboard.view,accounts.view,subscriptions.view,licences.view,coupons.view,coupons.manage}',true),
 ('finance','Finance','Revenue, payments and coupon cost reporting.','{dashboard.view,revenue.view,accounts.view,subscriptions.view,payments.view,licences.view,coupons.view,audit.view}',true)
ON CONFLICT ("key") DO NOTHING;
