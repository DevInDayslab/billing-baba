import { describe, expect, test } from 'bun:test';

import { resolveIntegrationPlatformRequestUrl } from '../../src/modules/integrations/shared/integration-platform-url';

describe('resolveIntegrationPlatformRequestUrl', () => {
  test('appends /v1 when base omits it', () => {
    expect(
      resolveIntegrationPlatformRequestUrl(
        'https://backend.example.com',
        '/integrations/billing-baba/platform/disconnect',
      ),
    ).toBe(
      'https://backend.example.com/v1/integrations/billing-baba/platform/disconnect',
    );
  });

  test('keeps single /v1 when base already ends with /v1', () => {
    expect(
      resolveIntegrationPlatformRequestUrl(
        'https://backend.example.com/v1',
        '/integrations/billing-baba/platform/link-state',
      ),
    ).toBe(
      'https://backend.example.com/v1/integrations/billing-baba/platform/link-state',
    );
  });
});
