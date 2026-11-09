import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import { requireIntegrationConfig } from './integration-context';
import { verifyPlatformHmacWithSecrets } from './integration-hmac';
import { PlatformSecretService } from './platform-secret.service';
import type { IntegrationRawBodyRequest } from './integration-request.types';
import { LEGACY_SIGNATURE_HEADER } from './integration-request.types';
import {
  INTEGRATION_HEADER_SIGNATURE,
  INTEGRATION_HEADER_TIMESTAMP,
} from './integration-request.types';

export function createPlatformHmacPreHandler(config: AppConfig) {
  return async function platformHmac(
    request: FastifyRequest,
    _reply: FastifyReply,
  ): Promise<void> {
    const rawRequest = request as IntegrationRawBodyRequest;
    const rawBody = rawRequest.rawBody?.toString('utf8') ?? '';
    const timestamp = request.headers[INTEGRATION_HEADER_TIMESTAMP];
    const signatureHeader =
      request.headers[INTEGRATION_HEADER_SIGNATURE] ??
      request.headers[LEGACY_SIGNATURE_HEADER];
    const timestampStr = Array.isArray(timestamp) ? timestamp[0] : timestamp;
    const signatureStr = Array.isArray(signatureHeader)
      ? signatureHeader[0]
      : signatureHeader;
    const integration = requireIntegrationConfig(config);
    const platformSecrets = new PlatformSecretService(integration);
    await platformSecrets.ensureInboundBootstrapped();
    const secrets = await platformSecrets.getInboundVerificationSecrets();
    verifyPlatformHmacWithSecrets(secrets, rawBody, timestampStr, signatureStr);
  };
}
