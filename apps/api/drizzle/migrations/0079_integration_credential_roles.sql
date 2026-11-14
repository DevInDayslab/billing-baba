CREATE TYPE "integration_credential_role" AS ENUM('verify_inbound', 'sign_outbound');--> statement-breakpoint
ALTER TABLE "integration_partner_credentials" ADD COLUMN "credential_role" "integration_credential_role" DEFAULT 'verify_inbound' NOT NULL;--> statement-breakpoint
CREATE TABLE "integration_inbound_events" (
	"integration_id" uuid NOT NULL,
	"event_id" uuid NOT NULL,
	"event_type" text NOT NULL,
	"processed_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "integration_inbound_events_integration_id_event_id_pk" PRIMARY KEY("integration_id","event_id")
);--> statement-breakpoint
ALTER TABLE "integration_inbound_events" ADD CONSTRAINT "integration_inbound_events_integration_id_business_integrations_integration_id_fk" FOREIGN KEY ("integration_id") REFERENCES "public"."business_integrations"("integration_id") ON DELETE cascade ON UPDATE no action;