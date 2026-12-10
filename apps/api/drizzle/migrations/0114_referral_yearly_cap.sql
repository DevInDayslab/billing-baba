-- Refer & earn: at most 60 free days per referrer in any rolling year (two 30-day referrals).
ALTER TABLE "referral_settings" ALTER COLUMN "max_total_reward_days" SET DEFAULT 60;--> statement-breakpoint
UPDATE "referral_settings" SET "max_total_reward_days" = 60 WHERE "max_total_reward_days" IS NULL OR "max_total_reward_days" > 60;
