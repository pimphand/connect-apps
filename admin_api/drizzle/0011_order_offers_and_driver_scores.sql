CREATE TYPE "public"."offer_status" AS ENUM('offered', 'accepted', 'declined', 'expired', 'superseded');--> statement-breakpoint
CREATE TABLE "order_offers" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"order_id" uuid NOT NULL,
	"driver_id" uuid NOT NULL,
	"wave" integer NOT NULL,
	"status" "offer_status" DEFAULT 'offered' NOT NULL,
	"offered_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"responded_at" timestamp with time zone
);
--> statement-breakpoint
ALTER TABLE "drivers" ADD COLUMN "score_x10" integer DEFAULT 1000 NOT NULL;--> statement-breakpoint
ALTER TABLE "drivers" ADD COLUMN "last_offered_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "drivers" ADD COLUMN "offers_received" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "drivers" ADD COLUMN "offers_accepted" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "offer_window_seconds" integer DEFAULT 15 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "offer_wave_size" integer DEFAULT 3 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "max_waves" integer DEFAULT 4 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "offer_total_deadline_seconds" integer DEFAULT 60 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "distance_tier_meters" integer DEFAULT 500 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "penalty_silent_x10" integer DEFAULT 5 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "penalty_decline_x10" integer DEFAULT 10 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "penalty_cancel_x10" integer DEFAULT 50 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "score_recovery_per_minute_x10" integer DEFAULT 1 NOT NULL;--> statement-breakpoint
ALTER TABLE "offer_settings" ADD COLUMN "score_recovery_per_order_x10" integer DEFAULT 5 NOT NULL;--> statement-breakpoint
ALTER TABLE "order_offers" ADD CONSTRAINT "order_offers_order_id_orders_id_fk" FOREIGN KEY ("order_id") REFERENCES "public"."orders"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "order_offers" ADD CONSTRAINT "order_offers_driver_id_drivers_id_fk" FOREIGN KEY ("driver_id") REFERENCES "public"."drivers"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "order_offers_order_driver_idx" ON "order_offers" USING btree ("order_id","driver_id");--> statement-breakpoint
CREATE INDEX "order_offers_driver_idx" ON "order_offers" USING btree ("driver_id","offered_at");