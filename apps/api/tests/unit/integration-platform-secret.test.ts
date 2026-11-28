import { afterEach, describe, expect, it } from 'bun:test';
import { resolveIntegrationPlatformSecret } from '../../src/config/integration-platform-secret';

describe('resolveIntegrationPlatformSecret', () => {
  const env = { ...process.env };

  afterEach(() => {
    process.env = { ...env };
  });

  it('prefers INTEGRATION_PLATFORM_SECRET', () => {
    process.env.INTEGRATION_PLATFORM_SECRET = 'primary';
    process.env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET = 'legacy';
    expect(resolveIntegrationPlatformSecret(process.env)).toBe('primary');
  });

  it('falls back to legacy NAZDIKWALA_INTEGRATION_PLATFORM_SECRET', () => {
    delete process.env.INTEGRATION_PLATFORM_SECRET;
    process.env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET = 'legacy';
    expect(resolveIntegrationPlatformSecret(process.env)).toBe('legacy');
  });
});
