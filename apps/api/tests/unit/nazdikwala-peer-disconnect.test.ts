import { describe, expect, test } from 'bun:test';

import {
  notifyNazdikwalaPlatformDisconnect,
} from '../../src/modules/integrations/nazdikwala/nazdikwala-peer-client';

describe('notifyNazdikwalaPlatformDisconnect', () => {
  test('returns false when fetch fails', async () => {
    const ok = await notifyNazdikwalaPlatformDisconnect({
      baseUrl: 'http://127.0.0.1:1',
      platformSecret: 'test-secret',
      nazdikwalaVendorId: 'vendor-id',
      integrationId: 'integration-id',
    });
    expect(ok).toBe(false);
  });
});
