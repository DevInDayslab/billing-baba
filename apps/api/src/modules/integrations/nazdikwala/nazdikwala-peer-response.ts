import { AppError } from '../../../shared/errors/app-error';

/** Why a request got no response (`status` 0). */
export type PeerFailure = 'not_configured' | 'no_credentials' | 'network';

export type PeerResponse = {
  ok: boolean;
  status: number;
  json?: unknown;
  failure?: PeerFailure;
};

export function peerData(peer: PeerResponse): Record<string, unknown> {
  const data = (peer.json as { data?: unknown } | undefined)?.data;
  if (!data || typeof data !== 'object') {
    throw new AppError(
      'INTEGRATION_PEER_ERROR',
      'Nazdik Wala sent an unexpected response',
      502,
    );
  }
  return data as Record<string, unknown>;
}

/**
 * Passes Nazdik Wala's reason through for refused actions. Its 401/403 are
 * about the server link, so they must not reach the app as its own auth error.
 */
export function peerError(peer: PeerResponse): AppError {
  if (peer.failure === 'not_configured') {
    return new AppError(
      'INTEGRATION_PEER_NOT_CONFIGURED',
      'The Nazdik Wala server address is not set up on Billing Baba',
      502,
    );
  }
  if (peer.failure === 'no_credentials') {
    return new AppError(
      'INTEGRATION_PEER_CREDENTIALS_MISSING',
      'The Nazdik Wala link has no usable key. Disconnect and connect again.',
      502,
    );
  }
  if (peer.status === 0) {
    return new AppError(
      'INTEGRATION_PEER_UNREACHABLE',
      'Could not reach Nazdik Wala. Please try again.',
      502,
    );
  }
  const body = (peer.json ?? {}) as {
    message?: unknown;
    error?: { message?: unknown };
  };
  const reason = String(body.error?.message ?? body.message ?? '').trim();
  if (peer.status === 404 && /^route .* not found$/i.test(reason)) {
    return new AppError(
      'INTEGRATION_PEER_OUTDATED',
      'The Nazdik Wala server does not support this yet',
      502,
    );
  }
  if ([400, 404, 409, 422].includes(peer.status)) {
    return new AppError(
      'ONLINE_ORDER_ACTION_REJECTED',
      reason || 'Nazdik Wala refused this action',
      peer.status,
    );
  }
  // The status and code tell a rejected link key apart from a fault on their side.
  const peerCode = (peer.json as { code?: unknown } | undefined)?.code;
  const detail = [peer.status, peerCode].filter(Boolean).join(' ');
  const summary =
    peer.status === 401 || peer.status === 403
      ? 'Nazdik Wala rejected the Billing Baba link'
      : 'Nazdik Wala could not process the request';
  return new AppError('INTEGRATION_PEER_ERROR', `${summary} (${detail})`, 502);
}
