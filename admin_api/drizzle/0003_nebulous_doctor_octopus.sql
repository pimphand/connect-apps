CREATE TABLE "driver_ledger" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"driver_wallet_id" uuid NOT NULL,
	"delta" bigint NOT NULL,
	"reason" text NOT NULL,
	"ref_order_id" uuid,
	"balance_after" bigint NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "driver_wallets" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"driver_id" uuid NOT NULL,
	"balance" bigint DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "driver_ledger" ADD CONSTRAINT "driver_ledger_driver_wallet_id_driver_wallets_id_fk" FOREIGN KEY ("driver_wallet_id") REFERENCES "public"."driver_wallets"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "driver_ledger" ADD CONSTRAINT "driver_ledger_ref_order_id_orders_id_fk" FOREIGN KEY ("ref_order_id") REFERENCES "public"."orders"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "driver_wallets" ADD CONSTRAINT "driver_wallets_driver_id_drivers_id_fk" FOREIGN KEY ("driver_id") REFERENCES "public"."drivers"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "driver_ledger_wallet_idx" ON "driver_ledger" USING btree ("driver_wallet_id","created_at");--> statement-breakpoint
CREATE UNIQUE INDEX "driver_ledger_order_reason_idx" ON "driver_ledger" USING btree ("ref_order_id","reason");--> statement-breakpoint
CREATE UNIQUE INDEX "driver_wallets_driver_idx" ON "driver_wallets" USING btree ("driver_id");