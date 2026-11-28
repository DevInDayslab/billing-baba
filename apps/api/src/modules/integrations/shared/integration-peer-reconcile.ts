/** When BB is connected, peer link-state must show a definite disconnect — not PENDING (link in flight). */
export function shouldBbDisconnectForPeerLinkState(
  peer: {
    connected: boolean;
    status?: string | null;
  } | null,
): boolean {
  if (!peer || peer.connected) {
    return false;
  }
  const status = (peer.status ?? '').toUpperCase();
  if (status === 'PENDING') {
    return false;
  }
  return true;
}
