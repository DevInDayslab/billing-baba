import { AppError } from '../../../shared/errors/app-error';

export function integrationError(
  code: string,
  message: string,
  statusCode: number,
  retryable = false,
): AppError {
  return new AppError(code, message, statusCode, null, retryable);
}

export const IntegrationErrors = {
  challengeExpired: () =>
    integrationError(
      'CHALLENGE_EXPIRED',
      'Link challenge has expired',
      409,
      false,
    ),
  challengeLocked: () =>
    integrationError(
      'CHALLENGE_LOCKED',
      'Link challenge is no longer valid',
      409,
      false,
    ),
  challengeInvalid: () =>
    integrationError(
      'CHALLENGE_INVALID',
      'Invalid link challenge or code',
      401,
      false,
    ),
  authorizationCodeExpired: () =>
    integrationError(
      'AUTHORIZATION_CODE_EXPIRED',
      'Authorization code has expired',
      409,
      false,
    ),
  authorizationCodeReplay: () =>
    integrationError(
      'AUTHORIZATION_CODE_REPLAY',
      'Authorization code has already been used',
      409,
      false,
    ),
  authorizationCodeInvalid: () =>
    integrationError(
      'AUTHORIZATION_CODE_INVALID',
      'Authorization code is not valid for this request',
      403,
      false,
    ),
  signatureInvalid: () =>
    integrationError(
      'INTEGRATION_SIGNATURE_INVALID',
      'Invalid integration signature',
      401,
      false,
    ),
  timestampSkew: () =>
    integrationError(
      'INTEGRATION_TIMESTAMP_SKEW',
      'Integration timestamp is outside the allowed window',
      401,
      false,
    ),
  nonceReplay: () =>
    integrationError(
      'INTEGRATION_NONCE_REPLAY',
      'Integration nonce has already been used',
      409,
      false,
    ),
  disconnected: () =>
    integrationError(
      'INTEGRATION_DISCONNECTED',
      'Integration is disconnected',
      403,
      false,
    ),
  alreadyConnected: () =>
    integrationError(
      'INTEGRATION_ALREADY_CONNECTED',
      'Integration is already connected for this business or vendor',
      409,
      false,
    ),
  invalidState: (detail: string) =>
    integrationError('INTEGRATION_INVALID_STATE', detail, 409, false),
  vendorMismatch: () =>
    integrationError(
      'INTEGRATION_VENDOR_MISMATCH',
      'Vendor does not match this integration',
      409,
      false,
    ),
  rateLimited: () =>
    integrationError(
      'INTEGRATION_RATE_LIMITED',
      'Too many integration requests',
      429,
      true,
    ),
  notConfigured: () =>
    integrationError(
      'INTEGRATION_NOT_CONFIGURED',
      'Nazdikwala integration is not configured on this server',
      503,
      false,
    ),
  forbiddenRole: () =>
    integrationError(
      'FORBIDDEN',
      'Only the business owner or manager can perform this action',
      403,
      false,
    ),
  integrationNotFound: () =>
    integrationError('NOT_FOUND', 'Integration not found', 404, false),
};
