import { loadAppConfig } from '../../../config/app_config';
import { emitNazdikwalaAvailability } from './nazdikwala-event-emitter';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import { getDb } from '../../../db/client';

/** ponytail: fire-and-forget; NW eventual consistency if BB crashes before emit */
export function scheduleNazdikwalaAvailabilityAfterStock(
  businessId: string,
  itemId: string,
): void {
  const config = loadAppConfig();
  if (!config.integration?.nazdikwalaApiBaseUrl) {
    return;
  }
  const db = getDb();
  if (!db) {
    return;
  }
  void (async () => {
    const repo = new NazdikwalaIntegrationRepository(db);
    const integration = await repo.findByBusinessId(businessId);
    if (!integration || integration.status !== 'connected') {
      return;
    }
    await emitNazdikwalaAvailability(config, {
      integrationId: integration.integrationId,
      businessId,
      itemId,
    });
  })().catch(() => undefined);
}
