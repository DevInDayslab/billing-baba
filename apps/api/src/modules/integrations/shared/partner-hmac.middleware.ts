import type { FastifyReply, FastifyRequest } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import { verifyHmacSignature, assertTimestampSkew } from './integration-hmac';
import { IntegrationErrors } from './integration-errors';
import type { IntegrationRawBodyRequest } from './integration-request.types';
import {
  INTEGRATION_HEADER_INTEGRATION_ID,
  INTEGRATION_HEADER_NONCE,
  INTEGRATION_HEADER_SIGNATURE,
  INTEGRATION_HEADER_TIMESTAMP,
  LEGACY_SIGNATURE_HEADER,
} from './integration-request.types';
import { NazdikwalaIntegrationService } from '../nazdikwala/nazdikwala-integration.service';

export function createPartnerHmacPreHandler(config: AppConfig) {
  const service = new NazdikwalaIntegrationService(config);

  return async function partnerHmac(
    request: FastifyRequest,
    _reply: FastifyReply,
  ): Promise<void> {
    const rawRequest = request as IntegrationRawBodyRequest;
    const rawBody = rawRequest.rawBody?.toString('utf8') ?? '';
    const timestamp = headerValue(
      request.headers[INTEGRATION_HEADER_TIMESTAMP],
    );
    const signature = headerValue(
      request.headers[INTEGRATION_HEADER_SIGNATURE] ??
        request.headers[LEGACY_SIGNATURE_HEADER],
    );
    const integrationId = headerValue(
      request.headers[INTEGRATION_HEADER_INTEGRATION_ID],
    );
    const nonce = headerValue(request.headers[INTEGRATION_HEADER_NONCE]);

    if (!timestamp || !signature || !integrationId || !nonce) {
      throw IntegrationErrors.signatureInvalid();
    }

    assertTimestampSkew(timestamp);

    const integration = await service.verifyPartnerRequest(
      integrationId,
      nonce,
    );
    const secrets = await service.loadPartnerSecrets(integrationId);
    if (secrets.length === 0) {
      throw IntegrationErrors.disconnected();
    }

    const valid = secrets.some((secret) =>
      verifyHmacSignature(secret, timestamp, rawBody, signature),
    );
    if (!valid) {
      throw IntegrationErrors.signatureInvalid();
    }

    rawRequest.integrationId = integrationId;
    rawRequest.integrationBusinessId = integration.businessId;
  };
}

function headerValue(value: string | string[] | undefined): string | undefined {
  if (Array.isArray(value)) {
    return value[0];
  }
  return value;
}
