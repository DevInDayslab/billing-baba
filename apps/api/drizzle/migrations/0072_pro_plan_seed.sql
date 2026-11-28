INSERT INTO "subscription_plans" ("plan", "name", "price", "duration_days", "is_active")
VALUES
  ('pro', 'Billing Baba Pro — 1 Month', 1000.0000, 30, true),
  ('pro', 'Billing Baba Pro — 3 Months', 2700.0000, 90, true),
  ('pro', 'Billing Baba Pro — 6 Months', 5100.0000, 180, true),
  ('pro', 'Billing Baba Pro — 1 Year', 9000.0000, 365, true)
ON CONFLICT ("plan","duration_days") DO UPDATE SET
  "name" = EXCLUDED."name",
  "price" = EXCLUDED."price",
  "is_active" = EXCLUDED."is_active",
  "updated_at" = now();
