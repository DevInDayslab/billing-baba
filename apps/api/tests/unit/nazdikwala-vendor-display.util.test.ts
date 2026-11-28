import { describe, expect, test } from 'bun:test';

import { resolveNazdikwalaAssetUrl } from '../../src/modules/integrations/nazdikwala/nazdikwala-vendor-display.util';

describe('resolveNazdikwalaAssetUrl', () => {
  test('prefixes media path without duplicating /v1', () => {
    const resolved = resolveNazdikwalaAssetUrl(
      'https://backend-production-55e64.up.railway.app/v1',
      '/v1/media/11111111-1111-4111-8111-111111111111/content',
    );
    expect(resolved).toBe(
      'https://backend-production-55e64.up.railway.app/v1/media/11111111-1111-4111-8111-111111111111/content',
    );
  });

  test('returns https urls unchanged', () => {
    const url = 'https://cdn.example.com/shop.png';
    expect(resolveNazdikwalaAssetUrl('https://ignored/v1', url)).toBe(url);
  });
});
