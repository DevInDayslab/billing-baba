import { describe, expect, test } from 'bun:test';
import {
  decodePairingQrPayload,
  encodePairingQrPayload,
} from '../../src/modules/integrations/shared/pairing-qr-payload';

describe('pairing-qr-payload', () => {
  test('round-trips challenge id and code', () => {
    const id = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
    const raw = encodePairingQrPayload(id, '123456');
    expect(raw).toMatch(/^billingbaba:\/\/pairing\/v1\//);
    expect(raw).not.toContain('?code=');
    const decoded = decodePairingQrPayload(raw);
    expect(decoded?.c).toBe(id);
    expect(decoded?.p).toBe('123456');
  });
});
