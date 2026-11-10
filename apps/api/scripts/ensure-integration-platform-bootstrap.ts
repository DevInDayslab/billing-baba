/**
 * Non-destructive: ensures inbound platform secret DB row exists (optional for HMAC).
 * Safe to run on production via `railway run bun run scripts/ensure-integration-platform-bootstrap.ts`.
 */
import 'dotenv/config';
import { loadIntegrationConfig } from '../src/config/integration.config';
import { PlatformSecretService } from '../src/modules/integrations/shared/platform-secret.service';

const integration = loadIntegrationConfig();
if (!integration) {
  console.error('Integration env not configured (INTEGRATION_* on Railway)');
  process.exit(1);
}

const platform = new PlatformSecretService(integration);
await platform.ensureInboundBootstrapped();
console.log('Billing Baba integration platform bootstrap OK');
