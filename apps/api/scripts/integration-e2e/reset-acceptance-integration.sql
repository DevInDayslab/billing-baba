-- Acceptance-only: clear bilateral link state without breaking FKs.
-- Run against nazdikwala_integration_acceptance (never prod).

DELETE FROM integration_request_nonces;
DELETE FROM integration_partner_credentials;
UPDATE integration_idempotency_keys SET integration_id = NULL WHERE integration_id IS NOT NULL;
UPDATE integration_audit_events SET integration_id = NULL WHERE integration_id IS NOT NULL;

UPDATE vendor_integrations
SET
  integration_id = NULL,
  billing_baba_business_id = NULL,
  status = 'PENDING',
  settings = '{"default_marketplace_pricing_source":"BILLING_BABA"}'::jsonb
WHERE provider = 'BILLING_BABA';
