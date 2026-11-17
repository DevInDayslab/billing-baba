import { randomUUID } from 'node:crypto';
import type { AppConfig } from '../../../config/app_config';
import { computeIntegrationHmac } from '../shared/integration-hmac';
import {
  INTEGRATION_HEADER_INTEGRATION_ID,
  INTEGRATION_HEADER_NONCE,
  INTEGRATION_HEADER_SIGNATURE,
  INTEGRATION_HEADER_TIMESTAMP,
} from '../shared/integration-request.types';
import { NazdikwalaIntegrationService } from './nazdikwala-integration.service';

const PEER_TIMEOUT_MS = 12_000;

async function partnerRequest(
  config: AppConfig,
  input: {
    integrationId: string;
    method: 'GET' | 'POST';
    path: string;
    body?: Record<string, unknown>;
  },
): Promise<{ ok: boolean; status: number; json?: unknown }> {
  const baseUrl = config.integration?.nazdikwalaApiBaseUrl?.replace(/\/$/, '');
  if (!baseUrl) {
    return { ok: false, status: 0 };
  }

  const service = new NazdikwalaIntegrationService(config);
  const secrets = await service.loadSignOutboundSecrets(input.integrationId);
  if (secrets.length === 0) {
    return { ok: false, status: 0 };
  }

  const payload =
    input.method === 'GET' ? '' : JSON.stringify(input.body ?? {});
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = randomUUID();
  const secret = secrets[0]!;
  const signature = computeIntegrationHmac(secret, timestamp, payload);
  const url = `${baseUrl}${input.path.startsWith('/') ? '' : '/'}${input.path}`;

  try {
    const response = await fetch(url, {
      method: input.method,
      headers: {
        'content-type': 'application/json',
        [INTEGRATION_HEADER_TIMESTAMP]: timestamp,
        [INTEGRATION_HEADER_SIGNATURE]: signature,
        [INTEGRATION_HEADER_NONCE]: nonce,
        [INTEGRATION_HEADER_INTEGRATION_ID]: input.integrationId,
      },
      ...(input.method === 'POST' ? { body: payload } : {}),
      signal: AbortSignal.timeout(PEER_TIMEOUT_MS),
    });
    const json = await response.json().catch(() => undefined);
    return { ok: response.ok, status: response.status, json };
  } catch {
    return { ok: false, status: 0 };
  }
}

export async function getNazdikwalaPartner(
  config: AppConfig,
  input: {
    integrationId: string;
    path: string;
  },
): Promise<{ ok: boolean; status: number; json?: unknown }> {
  return partnerRequest(config, {
    integrationId: input.integrationId,
    method: 'GET',
    path: input.path,
  });
}

export async function postNazdikwalaPartner(
  config: AppConfig,
  input: {
    integrationId: string;
    path: string;
    body: Record<string, unknown>;
  },
): Promise<{ ok: boolean; status: number; json?: unknown }> {
  return partnerRequest(config, {
    integrationId: input.integrationId,
    method: 'POST',
    path: input.path,
    body: input.body,
  });
}

export async function postNazdikwalaPartnerWebhook(
  config: AppConfig,
  input: {
    integrationId: string;
    path: string;
    body: Record<string, unknown>;
  },
): Promise<{ ok: boolean; status: number }> {
  const baseUrl = config.integration?.nazdikwalaApiBaseUrl?.replace(/\/$/, '');
  if (!baseUrl) {
    return { ok: false, status: 0 };
  }

  const service = new NazdikwalaIntegrationService(config);
  const secrets = await service.loadSignOutboundSecrets(input.integrationId);
  if (secrets.length === 0) {
    return { ok: false, status: 0 };
  }

  const payload = JSON.stringify(input.body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const nonce = randomUUID();
  const secret = secrets[0]!;
  const signature = computeIntegrationHmac(secret, timestamp, payload);
  const url = `${baseUrl}${input.path.startsWith('/') ? '' : '/'}${input.path}`;

  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        [INTEGRATION_HEADER_TIMESTAMP]: timestamp,
        [INTEGRATION_HEADER_SIGNATURE]: signature,
        [INTEGRATION_HEADER_NONCE]: nonce,
        [INTEGRATION_HEADER_INTEGRATION_ID]: input.integrationId,
      },
      body: payload,
      signal: AbortSignal.timeout(PEER_TIMEOUT_MS),
    });
    return { ok: response.ok || response.status === 202, status: response.status };
  } catch {
    return { ok: false, status: 0 };
  }
}