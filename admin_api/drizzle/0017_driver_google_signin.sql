ALTER TABLE "drivers" ADD COLUMN "google_sub" text;--> statement-breakpoint
ALTER TABLE "drivers" ADD COLUMN "email" text;--> statement-breakpoint
CREATE UNIQUE INDEX "drivers_google_sub_idx" ON "drivers" USING btree ("google_sub");--> statement-breakpoint
CREATE UNIQUE INDEX "drivers_email_idx" ON "drivers" USING btree ("email");