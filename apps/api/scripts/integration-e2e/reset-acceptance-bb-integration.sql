-- Acceptance-only: disconnect BB side so a new vendor link can complete cleanly.
UPDATE business_integrations
SET
  status = 'disconnected',
  nazdikwala_vendor_id = NULL,
  last_error = NULL
WHERE provider = 'nazdikwala';
