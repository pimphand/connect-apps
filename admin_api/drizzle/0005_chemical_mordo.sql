ALTER TABLE "order_messages" ADD COLUMN "image_key" text;--> statement-breakpoint
ALTER TABLE "order_messages" ADD COLUMN "image_mime" text;--> statement-breakpoint
ALTER TABLE "order_messages" ADD COLUMN "image_width" integer;--> statement-breakpoint
ALTER TABLE "order_messages" ADD COLUMN "image_height" integer;--> statement-breakpoint
ALTER TABLE "order_messages" ADD COLUMN "image_bytes" integer;