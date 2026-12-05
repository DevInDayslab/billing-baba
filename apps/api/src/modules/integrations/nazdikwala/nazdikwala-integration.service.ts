import { randomUUID } from 'node:crypto';
import { getDb } from '../../../db/client';
import type { AppConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import {
  recordIntegrationAudit,
  type IntegrationAuditActor,
} from '../shared/integration-audit.service';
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
import { shouldBbDisconnectForPeerLinkState } from '../shared/integration-peer-reconcile';
import { encodePairingQrPayload } from '../shared/pairing-qr-payload';
import { PlatformSecretService } from '../shared/platform-secret.service';
import { StorageService } from '../../storage/storage.service';
import {
  fetchNazdikwalaLinkState,
  fetchNazdikwalaVendorDisplay,
  notifyNazdikwalaCatalogReconcile,
  notifyNazdikwalaPlatformDisconnect,
  notifyNazdikwalaRefreshLinkedBusiness,
} from './nazdikwala-peer-client';
import {
  getNazdikwalaPartner,
  postNazdikwalaPartner,
} from './nazdikwala-outbound-peer.client';
import { NazdikwalaIntegrationRepository } from './nazdikwala-integration.repository';
import {
  mergeVendorDisplay,
  needsVendorDisplayHydration,
  settingsPatchFromVendorProfile,
} from './nazdikwala-vendor-display.util';

export class NazdikwalaIntegrationService {
  private readonly repo: NazdikwalaIntegrationRepository;

  private async resolveBusinessLogoUrl(
    businessId: string,
  ): Promise<string | null> {
    const branding = await this.repo.findBusinessBranding(businessId);
    if (!branding) {
      return null;
    }
    let logoUrl = branding.logoUrl?.trim() || null;
    if (branding.logoMediaAssetId) {
      try {
        const storage = new StorageService({ config: this.config });
        const urls = await storage.resolveReadyAssetUrls([
          { businessId, assetId: branding.logoMediaAssetId },
        ]);
        logoUrl = urls.get(branding.logoMediaAssetId)?.trim() ?? logoUrl;
      } catch {
        // ponytail: fall back to stored logo_url when signed URL resolution fails
      }
    }
    return logoUrl;
  }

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
      existing ?? (await this.repo.upsertPendingIntegration(input.businessId));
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
    const codeLookupHash = hashChallengeCodeLookup(
      challengeCode,
      integrationCfg,
    );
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
      const matches =
        await this.repo.findActiveChallengesByCodeLookupHash(lookupHash);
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
    const businessLogoUrl = await this.resolveBusinessLogoUrl(
      challenge.businessId,
    );

    return {
      schema_version: 1 as const,
      link_challenge_id: challenge.linkChallengeId,
      billing_baba_business_id: challenge.businessId,
      business_display_name: businessDisplayName,
      ...(businessLogoUrl ? { business_logo_url: businessLogoUrl } : {}),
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

    const businessDisplayName =
      (await this.repo.findBusinessDisplayName(challenge.businessId)) ??
      'Billing Baba business';
    const businessLogoUrl = await this.resolveBusinessLogoUrl(
      challenge.businessId,
    );

    const summary = {
      schema_version: 1 as const,
      authorization_code: authCodePlain,
      integration_id: challenge.integrationId,
      billing_baba_business_id: challenge.businessId,
      business_display_name: businessDisplayName,
      ...(businessLogoUrl ? { business_logo_url: businessLogoUrl } : {}),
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
    nazdikwalaVendorDisplayName?: string;
    nazdikwalaPublicShopId?: string;
    nazdikwalaVendorCity?: string;
    nazdikwalaVendorState?: string;
    nazdikwalaVendorImageUrl?: string;
    nazdikwalaVendorVerified?: boolean;
    nazdikwalaBusinessType?: string;
    nazdikwalaPartnerSecret?: string;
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
    const ciphertext = encryptPartnerSecret(
      this.integrationConfig(),
      partnerSecret,
    );

    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      await txRepo.consumeAuthorizationCode(authRow.id);
      await txRepo.revokeAllCredentials(integration.integrationId);
      await txRepo.insertPartnerCredential({
        integrationId: integration.integrationId,
        secretCiphertext: ciphertext,
        keyVersion: 1,
        status: 'active',
        credentialRole: 'verify_inbound',
      });
      const nwSecret = input.nazdikwalaPartnerSecret?.trim();
      if (nwSecret && nwSecret.length >= 16) {
        const nwCiphertext = encryptPartnerSecret(
          this.integrationConfig(),
          nwSecret,
        );
        await txRepo.insertPartnerCredential({
          integrationId: integration.integrationId,
          secretCiphertext: nwCiphertext,
          keyVersion: 1,
          status: 'active',
          credentialRole: 'sign_outbound',
        });
      }
      assertTransition(integration.status as IntegrationStatus, 'connected');
      const connectedAt = new Date();
      const settingsPatch: Record<string, unknown> = {
        nazdikwala_connected_at: connectedAt.toISOString(),
      };
      const vendorName = input.nazdikwalaVendorDisplayName?.trim();
      if (vendorName) {
        settingsPatch.nazdikwala_vendor_display_name = vendorName;
      }
      const publicShopId = input.nazdikwalaPublicShopId?.trim();
      if (publicShopId) {
        settingsPatch.nazdikwala_public_shop_id = publicShopId;
      }
      const vendorCity = input.nazdikwalaVendorCity?.trim();
      if (vendorCity) {
        settingsPatch.nazdikwala_vendor_city = vendorCity;
      }
      const vendorState = input.nazdikwalaVendorState?.trim();
      if (vendorState) {
        settingsPatch.nazdikwala_vendor_state = vendorState;
      }
      const vendorImage = input.nazdikwalaVendorImageUrl?.trim();
      if (vendorImage) {
        settingsPatch.nazdikwala_vendor_image_url = vendorImage;
      }
      const businessType = input.nazdikwalaBusinessType?.trim();
      if (businessType) {
        settingsPatch.nazdikwala_business_type = businessType;
      }
      settingsPatch.nazdikwala_vendor_verified =
        input.nazdikwalaVendorVerified === true;
      await txRepo.updateIntegrationStatus(
        integration.integrationId,
        'connected',
        {
          nazdikwalaVendorId: input.nazdikwalaVendorId,
          lastEventAt: connectedAt,
          lastError: null,
          settings: settingsPatch,
        },
      );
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

    void this.notifyNazdikwalaCatalogReconcile(input.nazdikwalaVendorId);

    return summary;
  }

  async linkedBusinessDisplayForVendor(nazdikwalaVendorId: string) {
    const integration =
      await this.repo.findConnectedVendorConflict(nazdikwalaVendorId);
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }
    const name =
      (await this.repo.findBusinessDisplayName(integration.businessId)) ??
      'Billing Baba business';
    const businessLogoUrl = await this.resolveBusinessLogoUrl(
      integration.businessId,
    );
    return {
      schema_version: 1 as const,
      business_display_name: name,
      ...(businessLogoUrl ? { business_logo_url: businessLogoUrl } : {}),
    };
  }

  private integrationPeerConfig() {
    const integrationConfig = this.integrationConfig();
    return {
      baseUrl: integrationConfig.nazdikwalaApiBaseUrl,
      platformSecret: integrationConfig.platformSecret,
    };
  }

  private async syncVendorDisplayFromPeer(
    integration: NonNullable<
      Awaited<ReturnType<NazdikwalaIntegrationRepository['findByBusinessId']>>
    >,
    settings: Record<string, unknown>,
    options?: { force?: boolean; touchLastEventAt?: boolean },
  ): Promise<{
    settings: Record<string, unknown>;
    profile: Awaited<ReturnType<typeof fetchNazdikwalaVendorDisplay>>;
  }> {
    if (integration.status !== 'connected' || !integration.nazdikwalaVendorId) {
      return { settings, profile: null };
    }
    const { baseUrl, platformSecret } = this.integrationPeerConfig();
    if (!baseUrl) {
      return { settings, profile: null };
    }
    const shouldFetch =
      options?.force === true || needsVendorDisplayHydration(settings);
    if (!shouldFetch) {
      return { settings, profile: null };
    }
    const profile = await fetchNazdikwalaVendorDisplay({
      baseUrl,
      platformSecret,
      nazdikwalaVendorId: integration.nazdikwalaVendorId,
    });
    if (!profile) {
      return { settings, profile: null };
    }
    const connectedAt =
      typeof settings.nazdikwala_connected_at === 'string' &&
      settings.nazdikwala_connected_at.trim().length > 0
        ? undefined
        : integration.updatedAt;
    const patch = settingsPatchFromVendorProfile(profile, {
      connectedAt,
      force: options?.force === true,
    });
    await this.repo.updateIntegrationStatus(
      integration.integrationId,
      'connected',
      {
        ...(options?.touchLastEventAt ? { lastEventAt: new Date() } : {}),
        settings: patch,
      },
    );
    return { settings: { ...settings, ...patch }, profile };
  }

  async resyncVendorDisplay(input: {
    businessId: string;
    accountId: string;
    idempotencyKey: string;
  }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration || integration.status !== 'connected') {
      throw IntegrationErrors.integrationNotFound();
    }
    let settings =
      (integration.settings as Record<string, unknown> | undefined) ?? {};
    await this.syncVendorDisplayFromPeer(integration, settings, {
      force: true,
      touchLastEventAt: true,
    });
    if (integration.nazdikwalaVendorId) {
      await this.notifyNazdikwalaRefreshLinkedBusiness(
        integration.nazdikwalaVendorId,
      );
      await this.notifyNazdikwalaCatalogReconcile(
        integration.nazdikwalaVendorId,
      );
    }
    return this.getStatus(input.businessId);
  }

  async patchIntegrationSettings(input: {
    businessId: string;
    idempotencyKey: string;
    defaultMarketplacePricingSource?: 'BILLING_BABA' | 'NAZDIKWALA';
    orderPopupsEnabled?: boolean;
  }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration || integration.status !== 'connected') {
      throw IntegrationErrors.integrationNotFound();
    }
    const scope = 'nazdikwala_settings_patch';
    const requestHash = hashRequestBody({
      businessId: input.businessId,
      defaultMarketplacePricingSource: input.defaultMarketplacePricingSource,
      orderPopupsEnabled: input.orderPopupsEnabled,
    });
    const cached = await findIdempotentResponse<Record<string, unknown>>(
      scope,
      input.idempotencyKey,
      requestHash,
    );
    if (cached) {
      return cached;
    }
    const settingsPatch: Record<string, unknown> = {};
    if (input.defaultMarketplacePricingSource !== undefined) {
      settingsPatch.default_marketplace_pricing_source =
        input.defaultMarketplacePricingSource;
    }
    if (input.orderPopupsEnabled !== undefined) {
      settingsPatch.order_popups_enabled = input.orderPopupsEnabled;
    }
    await this.repo.updateIntegrationStatus(
      integration.integrationId,
      'connected',
      {
        settings: settingsPatch,
      },
    );
    const currentSettings =
      (integration.settings as Record<string, unknown> | undefined) ?? {};
    const merged = { ...currentSettings, ...settingsPatch };
    const result = {
      schema_version: 1,
      settings: {
        default_marketplace_pricing_source:
          merged.default_marketplace_pricing_source ?? 'BILLING_BABA',
        order_popups_enabled: merged.order_popups_enabled === true,
      },
    };
    await storeIdempotentResponse({
      scope,
      idempotencyKey: input.idempotencyKey,
      requestHash,
      response: result,
      businessId: input.businessId,
      integrationId: integration.integrationId,
    });
    return result;
  }

  async platformResyncVendorDisplay(nazdikwalaVendorId: string) {
    const integration =
      await this.repo.findConnectedVendorConflict(nazdikwalaVendorId);
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }
    const settings =
      (integration.settings as Record<string, unknown> | undefined) ?? {};
    await this.syncVendorDisplayFromPeer(integration, settings, {
      force: true,
      touchLastEventAt: true,
    });
    return { schema_version: 1 as const, ok: true };
  }

  private async notifyNazdikwalaRefreshLinkedBusiness(
    nazdikwalaVendorId: string,
  ): Promise<void> {
    const { baseUrl, platformSecret } = this.integrationPeerConfig();
    if (!baseUrl) return;
    await notifyNazdikwalaRefreshLinkedBusiness({
      baseUrl,
      platformSecret,
      nazdikwalaVendorId,
    });
  }

  private async notifyNazdikwalaCatalogReconcile(
    nazdikwalaVendorId: string,
  ): Promise<void> {
    const { baseUrl, platformSecret } = this.integrationPeerConfig();
    if (!baseUrl) return;
    await notifyNazdikwalaCatalogReconcile({
      baseUrl,
      platformSecret,
      nazdikwalaVendorId,
    });
  }

  async listCatalogImportCandidates(input: {
    businessId: string;
    cursor?: string;
    limit?: number;
  }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration?.integrationId || integration.status !== 'connected') {
      throw IntegrationErrors.integrationNotFound();
    }
    const params = new URLSearchParams();
    if (input.cursor) {
      params.set('cursor', input.cursor);
    }
    if (input.limit) {
      params.set('limit', String(input.limit));
    }
    const query = params.toString();
    const path = `/integrations/billing-baba/partner/catalog/import-candidates${
      query ? `?${query}` : ''
    }`;
    const peer = await getNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path,
    });
    if (!peer.ok) {
      throw new AppError(
        'NAZDIKWALA_PEER_ERROR',
        'Could not load catalog import candidates',
        peer.status || 502,
      );
    }
    const json = peer.json as { data?: Record<string, unknown> } | undefined;
    return { data: json?.data ?? json };
  }

  async importCatalogProducts(input: {
    businessId: string;
    idempotencyKey: string;
    items: Array<{
      billing_baba_item_id: string;
      price_minor?: number;
      mrp_minor?: number;
      is_available?: boolean;
    }>;
  }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration?.integrationId || integration.status !== 'connected') {
      throw IntegrationErrors.integrationNotFound();
    }
    const peer = await postNazdikwalaPartner(this.config, {
      integrationId: integration.integrationId,
      path: '/integrations/billing-baba/partner/catalog/import',
      body: {
        schema_version: 1,
        idempotency_key: input.idempotencyKey,
        items: input.items,
      },
    });
    if (!peer.ok) {
      throw new AppError(
        'NAZDIKWALA_PEER_ERROR',
        'Catalog import failed',
        peer.status || 502,
      );
    }
    const json = peer.json as { data?: Record<string, unknown> } | undefined;
    return { data: json?.data ?? json };
  }

  async getStatus(businessId: string) {
    let integration = await this.repo.findByBusinessId(businessId);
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
    if (integration.status === 'connected' && integration.nazdikwalaVendorId) {
      const reconciled = await this.reconcilePeerDisconnected(integration);
      if (reconciled) {
        integration =
          (await this.repo.findByBusinessId(businessId)) ?? integration;
      }
    }
    let settings =
      (integration.settings as Record<string, unknown> | undefined) ?? {};
    let connected = integration.status === 'connected';
    const { baseUrl } = this.integrationPeerConfig();

    if (!connected) {
      return {
        data: {
          schema_version: 1,
          connected: false,
          status: integration.status.toUpperCase(),
          integration_id: integration.integrationId,
          nazdikwala_vendor_id: integration.nazdikwalaVendorId,
          last_event_at: integration.lastEventAt?.toISOString() ?? null,
          last_error: integration.lastError,
          link_health: integration.lastError ? 'error' : 'degraded',
        },
      };
    }

    const synced = await this.syncVendorDisplayFromPeer(integration, settings);
    settings = synced.settings;
    const vendorProfile = synced.profile;

    const display = mergeVendorDisplay(
      settings,
      vendorProfile,
      baseUrl ?? undefined,
      connected ? integration.updatedAt : null,
    );

    const refreshed = await this.repo.findByBusinessId(businessId);
    const lastEventAt =
      refreshed?.lastEventAt ?? integration.lastEventAt ?? null;

    return {
      data: {
        schema_version: 1,
        connected,
        status: integration.status.toUpperCase(),
        integration_id: integration.integrationId,
        nazdikwala_vendor_id: integration.nazdikwalaVendorId,
        nazdikwala_shop_id: display.publicShopId,
        nazdikwala_vendor_name: display.vendorName,
        nazdikwala_vendor_city: display.city,
        nazdikwala_vendor_state: display.state,
        nazdikwala_vendor_image_url: display.imageUrl,
        nazdikwala_vendor_verified: display.verified,
        nazdikwala_business_type: display.businessType,
        connected_at: display.connectedAt,
        last_event_at: lastEventAt?.toISOString() ?? null,
        last_error: connected ? null : integration.lastError,
        link_health: connected
          ? 'ok'
          : integration.lastError
            ? 'error'
            : 'degraded',
        sync_status_message: connected ? 'In sync' : null,
        order_popups_enabled: settings.order_popups_enabled === true,
      },
    };
  }

  async disconnect(input: { businessId: string; accountId: string }) {
    const integration = await this.repo.findByBusinessId(input.businessId);
    if (!integration) {
      throw IntegrationErrors.integrationNotFound();
    }
    if (integration.status !== 'connected') {
      return {
        data: {
          schema_version: 1,
          integration_id: integration.integrationId,
          status: 'DISCONNECTED',
          already_disconnected: true,
        },
      };
    }

    const vendorId = integration.nazdikwalaVendorId;
    await this.disconnectIntegrationRecord(integration, {
      actor: 'user_jwt',
      businessId: input.businessId,
      accountId: input.accountId,
    });

    if (vendorId) {
      void this.notifyNazdikwalaPlatformDisconnect(
        vendorId,
        integration.integrationId,
      ).then((peerOk) => {
        if (!peerOk) {
          void recordIntegrationAudit({
            integrationId: integration.integrationId,
            businessId: input.businessId,
            eventType: 'integration.disconnected_peer_failed',
            actor: 'user_jwt',
            accountId: input.accountId,
          });
        }
      });
    }

    return {
      data: {
        schema_version: 1,
        integration_id: integration.integrationId,
        status: 'DISCONNECTED',
      },
    };
  }

  async platformLinkStateForVendor(nazdikwalaVendorId: string) {
    return this.vendorLinkStateForPlatform(nazdikwalaVendorId);
  }

  private async vendorLinkStateForPlatform(nazdikwalaVendorId: string) {
    const integration =
      await this.repo.findByNazdikwalaVendorId(nazdikwalaVendorId);
    if (!integration) {
      return {
        schema_version: 1 as const,
        connected: false,
        status: 'DISCONNECTED',
        integration_id: null,
      };
    }
    const connected = integration.status === 'connected';
    return {
      schema_version: 1 as const,
      connected,
      status: integration.status.toUpperCase(),
      integration_id: integration.integrationId,
    };
  }

  async platformDisconnectByVendor(nazdikwalaVendorId: string) {
    const integration =
      await this.repo.findConnectedVendorConflict(nazdikwalaVendorId);
    if (!integration) {
      return {
        schema_version: 1 as const,
        status: 'DISCONNECTED',
        ok: true,
        already_disconnected: true,
      };
    }
    await this.disconnectIntegrationRecord(integration, {
      actor: 'platform_hmac',
      businessId: integration.businessId,
    });
    return {
      schema_version: 1 as const,
      status: 'DISCONNECTED',
      ok: true,
      integration_id: integration.integrationId,
    };
  }

  private async reconcilePeerDisconnected(
    integration: NonNullable<
      Awaited<ReturnType<NazdikwalaIntegrationRepository['findByBusinessId']>>
    >,
  ): Promise<boolean> {
    const vendorId = integration.nazdikwalaVendorId;
    if (!vendorId) {
      return false;
    }
    const { baseUrl, platformSecret } = this.integrationPeerConfig();
    if (!baseUrl) {
      return false;
    }
    const peer = await fetchNazdikwalaLinkState({
      baseUrl,
      platformSecret,
      nazdikwalaVendorId: vendorId,
    });
    if (!shouldBbDisconnectForPeerLinkState(peer)) {
      return false;
    }
    if (
      peer!.integration_id &&
      peer!.integration_id !== integration.integrationId
    ) {
      return false;
    }
    await this.disconnectIntegrationRecord(integration, {
      actor: 'system',
      businessId: integration.businessId,
      metadata: { reason: 'peer_disconnected' },
    });
    return true;
  }

  private async disconnectIntegrationRecord(
    integration: NonNullable<
      Awaited<ReturnType<NazdikwalaIntegrationRepository['findByBusinessId']>>
    >,
    audit: {
      actor: IntegrationAuditActor;
      businessId: string;
      accountId?: string;
      metadata?: Record<string, unknown>;
    },
  ): Promise<void> {
    if (integration.status === 'disconnected') {
      return;
    }
    const db = getDb()!;
    await db.transaction(async (tx) => {
      const txRepo = new NazdikwalaIntegrationRepository(tx);
      await txRepo.revokeAllCredentials(integration.integrationId);
      await txRepo.invalidatePendingAuthorizationCodes(
        integration.integrationId,
        'DISCONNECTED',
      );
      assertTransition(integration.status as 'connected', 'disconnected');
      await txRepo.updateIntegrationStatus(
        integration.integrationId,
        'disconnected',
        { lastEventAt: new Date() },
      );
    });

    await recordIntegrationAudit({
      integrationId: integration.integrationId,
      businessId: audit.businessId,
      eventType: 'integration.disconnected',
      actor: audit.actor,
      accountId: audit.accountId,
      metadata: audit.metadata,
    });
  }

  private async notifyNazdikwalaPlatformDisconnect(
    nazdikwalaVendorId: string,
    integrationId: string,
  ): Promise<boolean> {
    const { baseUrl, platformSecret } = this.integrationPeerConfig();
    if (!baseUrl) {
      return false;
    }
    return notifyNazdikwalaPlatformDisconnect({
      baseUrl,
      platformSecret,
      nazdikwalaVendorId,
      integrationId,
    });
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
    const ciphertext = encryptPartnerSecret(
      this.integrationConfig(),
      partnerSecret,
    );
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
        throw IntegrationErrors.invalidState(
          'Partner credential insert failed',
        );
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
    const ciphertext = encryptPartnerSecret(
      this.integrationConfig(),
      partnerSecret,
    );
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
      await txRepo.updateIntegrationStatus(
        integration.integrationId,
        'connected',
        {
          nazdikwalaVendorId: input.nazdikwalaVendorId,
          lastEventAt: new Date(),
          lastError: null,
        },
      );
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
    return this.decryptCredentialSecrets(rows);
  }

  async loadSignOutboundSecrets(integrationId: string): Promise<string[]> {
    const rows = await this.repo.listSignOutboundCredentials(
      integrationId,
      new Date(),
    );
    return this.decryptCredentialSecrets(rows);
  }

  private decryptCredentialSecrets(
    rows: Array<{ secretCiphertext: string }>,
  ): string[] {
    const secrets: string[] = [];
    for (const row of rows) {
      try {
        const secret = decryptPartnerSecret(
          this.integrationConfig(),
          row.secretCiphertext,
        );
        if (secret.trim().length > 0) {
          secrets.push(secret);
        }
      } catch {
        continue;
      }
    }
    return secrets;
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
