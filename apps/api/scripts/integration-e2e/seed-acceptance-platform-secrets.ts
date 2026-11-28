/**
 * Reseeds BB inbound Nazdikwala platform secret from acceptance env (idempotent).
 */
import 'dotenv/config';
import { eq } from 'drizzle-orm';
import { loadIntegrationConfig } from '../../src/config/integration.config';
import { getDb } from '../../src/db/client';
import { integrationPlatformSecrets } from '../../src/db/schema/integrations/tables';
import { PlatformSecretService } from '../../src/modules/integrations/shared/platform-secret.service';

const integration = loadIntegrationConfig();
if (!integration) {
  throw new Error('Integration env not configured');
}
const inbound =
  process.env.INTEGRATION_PLATFORM_SECRET ??
  process.env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET;
if (!inbound) {
  throw new Error('INTEGRATION_PLATFORM_SECRET required');
}

const db = getDb();
if (!db) {
  throw new Error('DATABASE_URL required');
}

await db
  .delete(integrationPlatformSecrets)
  .where(eq(integrationPlatformSecrets.counterpart, 'nazdikwala'));

const platform = new PlatformSecretService(integration);
await platform.ensureInboundBootstrapped();
console.log('acceptance BB platform secrets ready');
process.exit(0);
