import { randomUUID } from 'node:crypto';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { recordIntegrationAudit } from '../shared/integration-audit.service';
import {
  decryptPartnerSecret,
  encryptPartnerSecret,
  generateAuthorizationCode,
  generatePartnerSecret,
  generateSixDigitChallengeCode,
  hashChallengeCode,
  hashChallengeCodeLookup,
  hashOpaqueToken,
  verifyChallengeCode,
} from '../shared/integration-crypto.service';
import {
  findIdempotentResponse,
  hashRequestBody,
  storeIdempotentResponse,
} from '../shared/integration-idempotency.service';
import {
  assertAuthorizeRateLimits,
  assertPreviewCodeRateLimits,
} from '../shared/integration-rate-limit.service';
import { IntegrationErrors } from '../shared/integration-errors';
import {
  assertTransition,
  type IntegrationStatus,
} from '../shared/integration-state-machine';
import { requireIntegrationConfig } from '../shared/integration-context';
import { encodePairingQrPayload } from '../shared/pairing-qr-payload';
import { PlatformSecretService } from '../shared/platform-secret.service';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';

export class NazdikwalaIntegrationService {
  private readonly repo: NazdikwalaIntegrationRepository;

  constructor(private readonly config: AppConfig) {
    const db = getDb();
    if (!db) {
      throw new Error('Database is not configured');
    }
    this.repo = new NazdikwalaIntegrationRepository(db);
  }

  private integrationConfig() {
    return requireIntegrationConfig(this.config);
  }

  private assertConfigured(): void {
    requireIntegrationConfig(this.config);
  }

  async linkInitiate(input: {
    businessId: string;
    accountId: string;
    idempotencyKey: string;
    jwtBusinessId?: string;
  }) {
    this.assertConfigured();
    if (input.jwtBusinessId && input.jwtBusinessId !== input.businessId) {
      throw new AppError('FORBIDDEN', 'Business scope mismatch', 403);
    }

    const scope = 'link_initiate';
    const requestHash = hashRequestBody({
      businessId: input.businessId,
      idempotencyKey: input.idempotencyKey,
    });
    const cached = await findIdempotentResponse<{
      data: Record<string, unknown>;
    }>(scope, input.idempotencyKey, requestHash);
    if (cached) {
      return cached;
    }

    const existing = await this.repo.findByBusinessId(input.businessId);
    const integration =
      existing ??
      (await this.repo.upsertPendingIntegration(input.businessId));
    if (integration.status === 'connected') {
      throw IntegrationErrors.alreadyConnected();
    }

    const challengeCode = generateSixDigitChallengeCode();
    const linkChallengeId = randomUUID();
    const integrationCfg = this.integrationConfig();
    const codeHash = hashChallengeCode(
      linkChallengeId,
      challengeCode,
      integrationCfg,
    );
    const codeLookupHash = hashChallengeCodeLookup(challengeCode, integrationCfg);
    const expiresAt = new Date(
      Date.now() + integrationCfg.operational.challengeTtlMinutes * 60_000,
    );
    const challenge = await this.repo.insertChallenge({
      linkChallengeId,
      businessId: input.businessId,
      integrationId: integration.integrationId,
      codeHash,
      codeLookupHash,
      expiresAt,
      maxAttempts: integrationCfg.operational.challengeMaxAttempts,
    });

    const qrPayload = encodePairingQrPayload(
      challenge.linkChallengeId,
      challengeCode,
    );

    const response = {
      data: {
        schema_version: 1,
        link_challenge_id: challenge.linkChallengeId,
        challenge_code: challengeCode,
        expires_at: expiresAt.toISOString(),
        integration_id: integration.integrationId,
        qr_payload: qrPayload,
      },
    };

    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response,
      businessId: input.businessId,
      integrationId: integration.integrationId,
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: input.businessId,
      eventType: 'integration.link.initiated',
      actor: 'user_jwt',
      accountId: input.accountId,
      metadata: { link_challenge_id: challenge.linkChallengeId },
    });

    return response;
  }

  /** Non-consuming validation for confirmation UI; authorize+complete re-validate. */
  async linkPreview(input: {
    linkChallengeId?: string;
    challengeCode?: string;
    clientIp: string;
    correlationId?: string;
  }) {
    this.assertConfigured();

    const codeOnly = !input.linkChallengeId?.trim();
    let codeLookupHash: string | undefined;
    if (codeOnly && input.challengeCode?.trim()) {
      codeLookupHash = hashChallengeCodeLookup(
        input.challengeCode,
        this.integrationConfig(),
      );
      assertPreviewCodeRateLimits(
        this.integrationConfig(),
        input.clientIp,
        codeLookupHash,
      );
    } else if (input.linkChallengeId) {
      assertAuthorizeRateLimits(
        this.integrationConfig(),
        input.linkChallengeId,
        input.clientIp,
      );
    }

    let challenge = null as Awaited<
      ReturnType<NazdikwalaIntegrationRepository['findChallenge']>
    >;

    if (input.linkChallengeId?.trim()) {
      challenge = await this.repo.findChallenge(input.linkChallengeId);
    } else if (input.challengeCode?.trim()) {
      const lookupHash =
        codeLookupHash ??
        hashChallengeCodeLookup(input.challengeCode, this.integrationConfig());
      const matches = await this.repo.findActiveChallengesByCodeLookupHash(
        lookupHash,
      );
      if (matches.length !== 1) {
        throw IntegrationErrors.challengeInvalid();
      }
      challenge = matches[0]!;
    } else {
      throw IntegrationErrors.challengeInvalid();
    }

    if (!challenge) {
      throw IntegrationErrors.challengeInvalid();
    }
    if (challenge.invalidatedAt) {
      throw IntegrationErrors.challengeLocked();
    }
    if (challenge.consumedAt) {
      throw IntegrationErrors.challengeInvalid();
    }
    if (challenge.expiresAt.getTime() < Date.now()) {
      throw IntegrationErrors.challengeExpired();
    }

    if (input.challengeCode?.trim()) {
      const valid = verifyChallengeCode(
        challenge.linkChallengeId,
        input.challengeCode,
        challenge.codeHash,
        this.integrationConfig(),
      );
      if (!valid) {
        const nextAttempts = challenge.verificationAttemptCount + 1;
        const invalidate = nextAttempts >= challenge.maxAttempts;
        await this.repo.incrementChallengeAttempts(
          challenge.linkChallengeId,
          invalidate,
        );
        if (invalidate) {
          await recordIntegrationAudit({
            integrationId: challenge.integrationId,
            businessId: challenge.businessId,
            eventType: 'integration.challenge.locked',
            actor: 'platform_hmac',
            correlationId: input.correlationId,
          });
          throw IntegrationErrors.challengeLocked();
        }
        throw IntegrationErrors.challengeInvalid();
      }
    }

    const businessDisplayName =
      (await this.repo.findBusinessDisplayName(challenge.businessId)) ??
      'Billing Baba business';

    return {
      schema_version: 1 as const,
      link_challenge_id: challenge.linkChallengeId,
      billing_baba_business_id: challenge.businessId,
      business_display_name: businessDisplayName,
      expires_at: challenge.expiresAt.toISOString(),
    };
  }

  async linkAuthorize(input: {
    linkChallengeId: string;
    challengeCode: string;
    nazdikwalaVendorId: string;
    idempotencyKey: string;
    clientIp: string;
    correlationId?: string;
  }) {
    this.assertConfigured();

    const scope = 'link_authorize';
    const requestHash = hashRequestBody({
      link_challenge_id: input.linkChallengeId,
      challenge_code: input.challengeCode,
      nazdikwala_vendor_id: input.nazdikwalaVendorId,
    });
    const cached = await findIdempotentResponse<{
      schema_version: number;
      authorization_code: string;
      integration_id: string;
      billing_baba_business_id: string;
      expires_at: string;
    }>(scope, input.idempotencyKey, requestHash);
    if (cached) {
      return cached;
    }

    assertAuthorizeRateLimits(
      this.integrationConfig(),
      input.linkChallengeId,
      input.clientIp,
    );

    const challenge = await this.repo.findChallenge(input.linkChallengeId);
    if (!challenge) {
      throw IntegrationErrors.challengeInvalid();
    }
    if (challenge.invalidatedAt) {
      throw IntegrationErrors.challengeLocked();
    }
    if (challenge.consumedAt) {
      throw IntegrationErrors.challengeInvalid();
    }
    if (challenge.expiresAt.getTime() < Date.now()) {
      throw IntegrationErrors.challengeExpired();
    }

    const valid = verifyChallengeCode(
      challenge.linkChallengeId,
      input.challengeCode,
      challenge.codeHash,
      this.integrationConfig(),
    );
    if (!valid) {
      const nextAttempts = challenge.verificationAttemptCount + 1;
      const invalidate = nextAttempts >= challenge.maxAttempts;
      await this.repo.incrementChallengeAttempts(
        challenge.linkChallengeId,
        invalidate,
      );
      if (invalidate) {
        await recordIntegrationAudit({
          integrationId: challenge.integrationId,
          businessId: challenge.businessId,
          eventType: 'integration.challenge.locked',
          actor: 'platform_hmac',
          correlationId: input.correlationId,
        });
        throw IntegrationErrors.challengeLocked();
      }
      throw IntegrationErrors.challengeInvalid();
    }

    const vendorConflict = await this.repo.findConnectedVendorConflict(
      input.nazdikwalaVendorId,
      challenge.integrationId,
    );
    if (vendorConflict) {
      throw IntegrationErrors.alreadyConnected();
    }

    await this.repo.consumeChallenge(challenge.linkChallengeId);

    const authCodePlain = generateAuthorizationCode();
    const expiresAt = new Date(
      Date.now() +
        this.integrationConfig().operational.authCodeTtlSeconds * 1000,
    );
    await this.repo.insertAuthorizationCode({
      businessId: challenge.businessId,
      integrationId: challenge.integrationId,
      nazdikwalaVendorId: input.nazdikwalaVendorId,
      linkChallengeId: challenge.linkChallengeId,
      codeHash: hashOpaqueToken(authCodePlain),
      expiresAt,
    });

    const summary = {
      schema_version: 1 as const,
      authorization_code: authCodePlain,
      integration_id: challenge.integrationId,
      billing_baba_business_id: challenge.businessId,
      expires_at: expiresAt.toISOString(),
    };

    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response: summary,
      businessId: challenge.businessId,
      integrationId: challenge.integrationId,
    });

    await recordIntegrationAudit({
      integrationId: challenge.integrationId,
      businessId: challenge.businessId,
      eventType: 'integration.link.authorized',
      actor: 'platform_hmac',
      correlationId: input.correlationId,
      metadata: {
        link_challenge_id: challenge.linkChallengeId,
        nazdikwala_vendor_id: input.nazdikwalaVendorId,
      },
    });

    return summary;
  }

  async linkComplete(input: {
    authorizationCode: string;
    nazdikwalaVendorId: string;
    integrationId: string;
    idempotencyKey: string;
    correlationId?: string;
  }) {
    this.assertConfigured();

    const scope = 'link_complete';
    const requestHash = hashRequestBody({
      authorization_code: input.authorizationCode,
      nazdikwala_vendor_id: input.nazdikwalaVendorId,
      integration_id: input.integrationId,
    });
    const cached = await findIdempotentResponse<{
      schema_version: number;
      integration_id: string;
      status: string;
      partner_credentials_issued: boolean;
    }>(scope, input.idempotencyKey, requestHash);
    if (cached) {
      return cached;
    }

    const authRow = await this.repo.findAuthorizationCodeByHash(
      hashOpaqueToken(input.authorizationCode),
    );
    if (!authRow) {
      throw IntegrationErrors.authorizationCodeInvalid();
    }
    if (authRow.consumedAt) {
      throw IntegrationErrors.authorizationCodeReplay();
    }
    if (authRow.expiresAt.getTime() < Date.now()) {
      throw IntegrationErrors.authorizationCodeExpired();
    }
    if (
      authRow.integrationId !== input.integrationId ||
      authRow.nazdikwalaVendorId !== input.nazdikwalaVendorId
    ) {
      throw IntegrationErrors.authorizationCodeInvalid();
    }

    const integration = await this.repo.findByIntegrationId(
      input.integrationId,
    );
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }
    if (integration.businessId !== authRow.businessId) {
      throw IntegrationErrors.authorizationCodeInvalid();
    }

    const vendorConflict = await this.repo.findConnectedVendorConflict(
      input.nazdikwalaVendorId,
      integration.integrationId,
    );
    if (vendorConflict) {
      throw IntegrationErrors.alreadyConnected();
    }

    const db = getDb()!;
    const partnerSecret = generatePartnerSecret();
    const ciphertext = encryptPartnerSecret(this.integrationConfig(), partnerSecret);

    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      await txRepo.consumeAuthorizationCode(authRow.id);
      await txRepo.revokeAllCredentials(integration.integrationId);
      await txRepo.insertPartnerCredential({
        integrationId: integration.integrationId,
        secretCiphertext: ciphertext,
        keyVersion: 1,
        status: 'active',
      });
      assertTransition(
        integration.status as IntegrationStatus,
        'connected',
      );
      await txRepo.updateIntegrationStatus(integration.integrationId, 'connected', {
        nazdikwalaVendorId: input.nazdikwalaVendorId,
        lastEventAt: new Date(),
        lastError: null,
      });
    });

    const summary = {
      schema_version: 1 as const,
      integration_id: integration.integrationId,
      status: 'CONNECTED',
      billing_baba_business_id: integration.businessId,
      partner_credentials_issued: true,
      partner_secret: partnerSecret,
    };

    const storedSummary = {
      schema_version: 1,
      integration_id: integration.integrationId,
      status: 'CONNECTED',
      partner_credentials_issued: true,
    };

    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response: storedSummary,
      integrationId: integration.integrationId,
      businessId: integration.businessId,
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: integration.businessId,
      eventType: 'integration.link.completed',
      actor: 'platform_hmac',
      correlationId: input.correlationId,
    });

    return summary;
  }

  async getStatus(businessId: string) {
    const integration = await this.repo.findByBusinessId(businessId);
    if (!integration) {
      return {
        data: {
          schema_version: 1,
          connected: false,
          status: 'PENDING',
          integration_id: null,
          nazdikwala_vendor_id: null,
          last_event_at: null,
          last_error: null,
          link_health: 'error',
        },
      };
    }
    return {
      data: {
        schema_version: 1,
        connected: integration.status === 'connected',
        status: integration.status.toUpperCase(),
        integration_id: integration.integrationId,
        nazdikwala_vendor_id: integration.nazdikwalaVendorId,
        last_event_at: integration.lastEventAt?.toISOString() ?? null,
        last_error: integration.lastError,
        link_health:
          integration.status === 'connected'
            ? 'ok'
            : integration.lastError
              ? 'error'
              : 'degraded',
      },
    };
  }

  async disconnect(input: {
    businessId: string;
    accountId: string;
  }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration || integration.status !== 'connected') {
      throw IntegrationErrors.invalidState(
        'Integration is not connected',
      );
    }

    const db = getDb()!;
    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      await txRepo.revokeAllCredentials(integration.integrationId);
      await txRepo.invalidatePendingAuthorizationCodes(
        integration.integrationId,
        'DISCONNECTED',
      );
      assertTransition('connected', 'disconnected');
      await txRepo.updateIntegrationStatus(
        integration.integrationId,
        'disconnected',
        { lastEventAt: new Date() },
      );
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: input.businessId,
      eventType: 'integration.disconnected',
      actor: 'user_jwt',
      accountId: input.accountId,
    });

    return {
      data: {
        schema_version: 1,
        integration_id: integration.integrationId,
        status: 'DISCONNECTED',
      },
    };
  }

  async rotateCredentials(input: {
    businessId: string;
    accountId: string;
    idempotencyKey: string;
  }) {
    this.assertConfigured();
    const integration = await this.repo.findByBusinessId(input.businessId);
    const scope = 'credentials_rotate';
    const requestHash = hashRequestBody({ business_id: input.businessId });
    const cached = await findIdempotentResponse<{
      data: Record<string, unknown>;
    }>(scope, input.idempotencyKey, requestHash);
    if (cached) {
      return cached;
    }

    if (!integration || integration.status !== 'connected') {
      throw IntegrationErrors.invalidState(
        'Integration must be connected to rotate credentials',
      );
    }

    const partnerSecret = generatePartnerSecret();
    const ciphertext = encryptPartnerSecret(this.integrationConfig(), partnerSecret);
    const graceExpiresAt = new Date(
      Date.now() +
        this.integrationConfig().operational.credentialRotationGraceHours *
        3_600_000,
    );

    const db = getDb()!;
    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      const newCred = await txRepo.insertPartnerCredential({
        integrationId: integration.integrationId,
        secretCiphertext: ciphertext,
        keyVersion: Math.floor(Date.now() / 1000),
        status: 'active',
      });
      if (!newCred) {
        throw IntegrationErrors.invalidState('Partner credential insert failed');
      }
      await txRepo.markOtherCredentialsRotating(
        integration.integrationId,
        newCred.id,
        graceExpiresAt,
      );
    });

    const response = {
      data: {
        schema_version: 1,
        integration_id: integration.integrationId,
        partner_secret: partnerSecret,
        grace_expires_at: graceExpiresAt.toISOString(),
      },
    };

    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response: {
        data: {
          schema_version: 1,
          integration_id: integration.integrationId,
          grace_expires_at: graceExpiresAt.toISOString(),
        },
      },
      businessId: input.businessId,
      integrationId: integration.integrationId,
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: input.businessId,
      eventType: 'integration.credentials.rotated',
      actor: 'user_jwt',
      accountId: input.accountId,
    });

    return response;
  }

  async reconnect(input: {
    businessId: string;
    accountId: string;
    nazdikwalaVendorId: string;
    idempotencyKey: string;
  }) {
    this.assertConfigured();
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }

    const scope = 'reconnect';
    const requestHash = hashRequestBody({
      business_id: input.businessId,
      nazdikwala_vendor_id: input.nazdikwalaVendorId,
    });
    const cached = await findIdempotentResponse<{
      data: Record<string, unknown>;
    }>(scope, input.idempotencyKey, requestHash);
    if (cached) {
      return cached;
    }

    if (integration.status !== 'disconnected') {
      throw IntegrationErrors.invalidState(
        'Integration must be disconnected to reconnect',
      );
    }
    if (
      integration.nazdikwalaVendorId &&
      integration.nazdikwalaVendorId !== input.nazdikwalaVendorId
    ) {
      throw IntegrationErrors.vendorMismatch();
    }

    const vendorConflict = await this.repo.findConnectedVendorConflict(
      input.nazdikwalaVendorId,
      integration.integrationId,
    );
    if (vendorConflict) {
      throw IntegrationErrors.alreadyConnected();
    }

    const partnerSecret = generatePartnerSecret();
    const ciphertext = encryptPartnerSecret(this.integrationConfig(), partnerSecret);
    const db = getDb()!;

    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      await txRepo.revokeAllCredentials(integration.integrationId);
      await txRepo.insertPartnerCredential({
        integrationId: integration.integrationId,
        secretCiphertext: ciphertext,
        keyVersion: Math.floor(Date.now() / 1000),
        status: 'active',
      });
      assertTransition('disconnected', 'connected');
      await txRepo.updateIntegrationStatus(integration.integrationId, 'connected', {
        nazdikwalaVendorId: input.nazdikwalaVendorId,
        lastEventAt: new Date(),
        lastError: null,
      });
    });

    const response = {
      data: {
        schema_version: 1,
        integration_id: integration.integrationId,
        status: 'CONNECTED',
        partner_secret: partnerSecret,
      },
    };

    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response: {
        data: {
          schema_version: 1,
          integration_id: integration.integrationId,
          status: 'CONNECTED',
        },
      },
      businessId: input.businessId,
      integrationId: integration.integrationId,
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: input.businessId,
      eventType: 'integration.reconnected',
      actor: 'user_jwt',
      accountId: input.accountId,
    });

    return response;
  }

  async verifyPartnerRequest(integrationId: string, nonce: string) {
    const integration = await this.repo.findByIntegrationId(integrationId);
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }
    if (integration.status !== 'connected') {
      throw IntegrationErrors.disconnected();
    }
    const inserted = await this.repo.insertNonce(integrationId, nonce);
    if (!inserted) {
      throw IntegrationErrors.nonceReplay();
    }
    return integration;
  }

  async loadPartnerSecrets(integrationId: string): Promise<string[]> {
    const rows = await this.repo.listVerifiableCredentials(
      integrationId,
      new Date(),
    );
    return rows.map((row) =>
      decryptPartnerSecret(this.integrationConfig(), row.secretCiphertext),
    );
  }

  async partnerPing() {
    return { data: { ok: true } };
  }

  async rotateInboundPlatformSecret(input: {
    businessId: string;
    accountId: string;
  }) {
    this.assertConfigured();
    const integration = await this.repo.findByBusinessId(input.businessId);
    const platform = new PlatformSecretService(this.integrationConfig());
    const result = await platform.rotateInboundPlatformSecret({
      accountId: input.accountId,
      businessId: input.businessId,
      integrationId: integration?.integrationId,
    });
    return {
      data: {
        schema_version: 1,
        platform_secret: result.platform_secret,
        grace_expires_at: result.grace_expires_at,
        direction: 'inbound',
        counterpart: 'nazdikwala',
      },
    };
  }
}
