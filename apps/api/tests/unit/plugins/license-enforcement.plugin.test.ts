import { describe, expect, it } from 'bun:test';
import { isLicenseExemptRequest } from '../../../src/plugins/license-enforcement.plugin';

describe('isLicenseExemptRequest', () => {
  it('exempts GET /api/v1/businesses without a license', () => {
    expect(isLicenseExemptRequest('GET', '/api/v1/businesses')).toBe(true);
    expect(isLicenseExemptRequest('GET', '/api/v1/businesses?foo=1')).toBe(
      true,
    );
  });

  it('exempts GET business profile for preview shell', () => {
    expect(isLicenseExemptRequest('GET', '/api/v1/business/profile')).toBe(
      true,
    );
    expect(isLicenseExemptRequest('PUT', '/api/v1/business/profile')).toBe(
      false,
    );
  });

  it('does not exempt mutating business routes', () => {
    expect(isLicenseExemptRequest('POST', '/api/v1/businesses')).toBe(false);
    expect(
      isLicenseExemptRequest('DELETE', '/api/v1/businesses/abc'),
    ).toBe(false);
  });

  it('exempts read-only inventory and sync pull without a license', () => {
    expect(isLicenseExemptRequest('GET', '/api/v1/inventory/items')).toBe(
      true,
    );
    expect(isLicenseExemptRequest('GET', '/api/v1/sync/pull')).toBe(true);
    expect(isLicenseExemptRequest('POST', '/api/v1/sync/bootstrap')).toBe(
      true,
    );
    expect(isLicenseExemptRequest('POST', '/api/v1/sync/devices')).toBe(true);
    expect(isLicenseExemptRequest('POST', '/api/v1/sync/push')).toBe(false);
  });

  it('exempts auth routes', () => {
    expect(isLicenseExemptRequest('GET', '/api/v1/auth/me')).toBe(true);
  });
});
