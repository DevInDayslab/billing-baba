import { AppError } from '../../../shared/errors/app-error';

export type PeerResponse = { ok: boolean; status: number; json?: unknown };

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
  return new AppError(
    'INTEGRATION_PEER_ERROR',
    'Nazdik Wala could not process the request',
    502,
  );
}
