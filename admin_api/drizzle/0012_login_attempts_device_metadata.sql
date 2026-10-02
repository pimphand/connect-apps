ALTER TABLE "login_attempts" ADD COLUMN "user_agent" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "platform" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "device_brand" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "device_model" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "os_name" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "os_version" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "app_version" text;--> statement-breakpoint
ALTER TABLE "login_attempts" ADD COLUMN "cpu_cores" integer;