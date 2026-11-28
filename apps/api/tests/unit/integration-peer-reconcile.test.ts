import { describe, expect, test } from 'bun:test';
import { shouldBbDisconnectForPeerLinkState } from '../../src/modules/integrations/shared/integration-peer-reconcile';

describe('shouldBbDisconnectForPeerLinkState', () => {
  test('skips when peer is null or connected', () => {
    expect(shouldBbDisconnectForPeerLinkState(null)).toBe(false);
    expect(
      shouldBbDisconnectForPeerLinkState({
        connected: true,
        status: 'CONNECTED',
      }),
    ).toBe(false);
  });

  test('does not disconnect while Nazdikwala link is still PENDING', () => {
    expect(
      shouldBbDisconnectForPeerLinkState({
        connected: false,
        status: 'PENDING',
        integration_id: 'same',
      }),
    ).toBe(false);
  });

  test('disconnects when peer is explicitly DISCONNECTED', () => {
    expect(
      shouldBbDisconnectForPeerLinkState({
        connected: false,
        status: 'DISCONNECTED',
        integration_id: 'same',
      }),
    ).toBe(true);
  });
});
