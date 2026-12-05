import { describe, expect, test } from 'bun:test';
import {
  isStaleOrderSnapshot,
  normalizeBbOrderStatus,
} from '../../src/modules/integrations/nazdikwala/nazdikwala-online-order-snapshot';
import { peerError } from '../../src/modules/integrations/nazdikwala/nazdikwala-peer-response';

describe('Nazdik Wala order snapshots', () => {
  const at = (iso: string) => ({ snapshot_at: iso });

  test('a late webhook does not overwrite a newer state', () => {
    expect(
      isStaleOrderSnapshot(
        at('2026-01-01T10:05:00Z'),
        at('2026-01-01T10:00:00Z'),
      ),
    ).toBe(true);
    expect(
      isStaleOrderSnapshot(
        at('2026-01-01T10:00:00Z'),
        at('2026-01-01T10:05:00Z'),
      ),
    ).toBe(false);
  });

  test('payloads from older servers are still applied', () => {
    expect(isStaleOrderSnapshot(at('2026-01-01T10:00:00Z'), {})).toBe(false);
    expect(isStaleOrderSnapshot({}, at('2026-01-01T10:00:00Z'))).toBe(false);
  });

  test('unknown statuses fall back to pending', () => {
    expect(normalizeBbOrderStatus('rejected')).toBe('rejected');
    expect(normalizeBbOrderStatus('something')).toBe('pending');
  });
});

describe('Nazdik Wala peer errors', () => {
  test('passes the refusal reason to the app', () => {
    const error = peerError({
      ok: false,
      status: 409,
      json: { statusCode: 409, message: 'Order acceptance window has expired' },
    });
    expect(error.statusCode).toBe(409);
    expect(error.message).toBe('Order acceptance window has expired');
  });

  test('never surfaces a server link auth failure as an app auth failure', () => {
    expect(peerError({ ok: false, status: 401 }).statusCode).toBe(502);
  });

  test('shows the status and code Nazdik Wala answered with', () => {
    expect(
      peerError({
        ok: false,
        status: 401,
        json: { code: 'INTEGRATION_SIGNATURE_INVALID' },
      }).message,
    ).toBe(
      'Nazdik Wala rejected the Billing Baba link (401 INTEGRATION_SIGNATURE_INVALID)',
    );
    expect(peerError({ ok: false, status: 500 }).message).toBe(
      'Nazdik Wala could not process the request (500)',
    );
  });

  test('tells a setup problem apart from a network one', () => {
    const code = (failure: 'not_configured' | 'no_credentials' | 'network') =>
      peerError({ ok: false, status: 0, failure }).code;

    expect(code('not_configured')).toBe('INTEGRATION_PEER_NOT_CONFIGURED');
    expect(code('no_credentials')).toBe('INTEGRATION_PEER_CREDENTIALS_MISSING');
    expect(code('network')).toBe('INTEGRATION_PEER_UNREACHABLE');
  });

  test('explains an unreachable or outdated server', () => {
    expect(peerError({ ok: false, status: 0 }).code).toBe(
      'INTEGRATION_PEER_UNREACHABLE',
    );
    expect(
      peerError({
        ok: false,
        status: 404,
        json: { message: 'Route POST:/v1/x not found' },
      }).code,
    ).toBe('INTEGRATION_PEER_OUTDATED');
  });
});
