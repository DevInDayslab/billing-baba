import type { IntegrationConfig } from '../../../config/integration.config';
import { IntegrationErrors } from './integration-errors';

type Bucket = { count: number; windowStart: number };

const challengeBuckets = new Map<string, Bucket>();
const ipBuckets = new Map<string, Bucket>();
const previewCodeBuckets = new Map<string, Bucket>();
const previewCodeLookupBuckets = new Map<string, Bucket>();

const WINDOW_MS = 60_000;

function checkBucket(
  map: Map<string, Bucket>,
  key: string,
  limit: number,
): void {
  const now = Date.now();
  const bucket = map.get(key);
  if (!bucket || now - bucket.windowStart >= WINDOW_MS) {
    map.set(key, { count: 1, windowStart: now });
    return;
  }
  bucket.count += 1;
  if (bucket.count > limit) {
    throw IntegrationErrors.rateLimited();
  }
}

export function assertAuthorizeRateLimits(
  integration: IntegrationConfig,
  linkChallengeId: string,
  clientIp: string,
): void {
  checkBucket(
    challengeBuckets,
    linkChallengeId,
    integration.operational.authorizeRateLimitPerChallenge,
  );
  checkBucket(
    ipBuckets,
    clientIp || 'unknown',
    integration.operational.authorizeRateLimitPerIp,
  );
}

/** Test helper — reset in-memory counters between cases. */
export function assertPreviewCodeRateLimits(
  integration: IntegrationConfig,
  clientIp: string,
  codeLookupHash?: string,
): void {
  checkBucket(
    previewCodeBuckets,
    clientIp || 'unknown',
    integration.operational.authorizeRateLimitPerIp,
  );
  if (codeLookupHash) {
    checkBucket(
      previewCodeLookupBuckets,
      codeLookupHash,
      integration.operational.authorizeRateLimitPerChallenge,
    );
  }
}

export function resetIntegrationRateLimitsForTests(): void {
  challengeBuckets.clear();
  ipBuckets.clear();
  previewCodeBuckets.clear();
  previewCodeLookupBuckets.clear();
}
