import type { FastifyRequest } from 'fastify';

export type IntegrationRawBodyRequest = FastifyRequest & {
  rawBody?: Buffer;
  integrationId?: string;
  integrationBusinessId?: string;
};

export const INTEGRATION_HEADER_TIMESTAMP = 'x-integration-timestamp';
export const INTEGRATION_HEADER_SIGNATURE = 'x-integration-signature';
export const INTEGRATION_HEADER_INTEGRATION_ID = 'x-integration-integration-id';
export const INTEGRATION_HEADER_NONCE = 'x-integration-nonce';
export const LEGACY_SIGNATURE_HEADER = 'x-nazdikwala-signature';
