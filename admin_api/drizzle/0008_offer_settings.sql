CREATE TABLE "offer_settings" (
	"id" text PRIMARY KEY NOT NULL,
	"radius_meters" integer NOT NULL,
	"updated_by" uuid,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "offer_settings" ADD CONSTRAINT "offer_settings_updated_by_staff_users_id_fk" FOREIGN KEY ("updated_by") REFERENCES "public"."staff_users"("id") ON DELETE set null ON UPDATE no action;
--> statement-breakpoint
INSERT INTO "offer_settings" ("id", "radius_meters") VALUES ('default', 10000) ON CONFLICT ("id") DO NOTHING;
