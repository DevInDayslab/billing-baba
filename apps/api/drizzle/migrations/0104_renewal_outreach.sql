CREATE TABLE IF NOT EXISTS "renewal_contacts" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"account_id" uuid NOT NULL REFERENCES "accounts"("id"),
	"admin_user_id" uuid,
	"admin_name" text,
	"channel" text NOT NULL,
	"outcome" text NOT NULL,
	"note" text,
	"coupon_code" text,
	"follow_up_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_renewal_contacts_account" ON "renewal_contacts" ("account_id","created_at");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_renewal_contacts_followup" ON "renewal_contacts" ("follow_up_at");--> statement-breakpoint
CREATE TABLE IF NOT EXISTS "account_assignments" (
	"account_id" uuid PRIMARY KEY NOT NULL REFERENCES "accounts"("id"),
	"admin_user_id" uuid NOT NULL REFERENCES "admin_users"("id"),
	"assigned_by" uuid,
	"assigned_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_account_assignments_admin" ON "account_assignments" ("admin_user_id");--> statement-breakpoint
UPDATE "admin_roles" SET "permissions" = (SELECT array_agg(DISTINCT p) FROM unnest("permissions" || '{outreach.view,outreach.log}'::text[]) p) WHERE "key" = 'support';--> statement-breakpoint
UPDATE "admin_roles" SET "permissions" = (SELECT array_agg(DISTINCT p) FROM unnest("permissions" || '{outreach.view,outreach.log,outreach.export}'::text[]) p), "description" = 'Sales reps: call expiring customers, offer coupons and log every contact.' WHERE "key" = 'sales_marketing';--> statement-breakpoint
INSERT INTO "admin_roles" ("key","name","description","permissions","is_system") VALUES
 ('sales_manager','Sales manager','Leads the sales team: assigns customers to reps, runs coupons and exports renewal lists.','{dashboard.view,accounts.view,subscriptions.view,licences.view,licences.extend,coupons.view,coupons.manage,outreach.view,outreach.log,outreach.assign,outreach.export}',true)
ON CONFLICT ("key") DO NOTHING;
