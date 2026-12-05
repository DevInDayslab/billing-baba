import { and, desc, eq, gt, inArray, isNull, or, sql } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { businesses } from '../../../db/schema/business/tables';
import {
  businessIntegrations,
  integrationAuthorizationCodes,
  integrationInboundEvents,
  integrationLinkChallenges,
  integrationPartnerCredentials,
  integrationRequestNonces,
} from '../../../db/schema/integrations/tables';
import { onlineOrders } from '../../../db/schema/sync/tables';
import type { IntegrationStatus } from '../shared/integration-state-machine';

export class NazdikwalaIntegrationRepository {
  constructor(private readonly db: Database) {}

  async findByBusinessId(businessId: string) {
    const [row] = await this.db
      .select()
      .from(businessIntegrations)
      .where(
        and(
          eq(businessIntegrations.businessId, businessId),
          eq(businessIntegrations.provider, 'nazdikwala'),
        ),
      )
      .limit(1);
    return row ?? null;
  }

  async findByIntegrationId(integrationId: string) {
    const [row] = await this.db
      .select()
      .from(businessIntegrations)
      .where(eq(businessIntegrations.integrationId, integrationId))
      .limit(1);
    return row ?? null;
  }

  async upsertPendingIntegration(businessId: string, integrationId?: string) {
    const existing = await this.findByBusinessId(businessId);
    if (existing) {
      return existing;
    }
    const [row] = await this.db
      .insert(businessIntegrations)
      .values({
        ...(integrationId ? { integrationId } : {}),
        businessId,
        provider: 'nazdikwala',
        status: 'pending',
        settings: { default_marketplace_pricing_source: 'BILLING_BABA' },
      })
      .returning();
    if (!row) {
      throw new Error('Failed to create pending integration');
    }
    return row;
  }

  async updateIntegrationStatus(
    integrationId: string,
    status: IntegrationStatus,
    extra?: {
      nazdikwalaVendorId?: string;
      lastEventAt?: Date;
      lastError?: string | null;
      settings?: Record<string, unknown>;
    },
  ) {
    let settingsPatch: Record<string, unknown> | undefined;
    if (extra?.settings) {
      const [existing] = await this.db
        .select({ settings: businessIntegrations.settings })
        .from(businessIntegrations)
        .where(eq(businessIntegrations.integrationId, integrationId))
        .limit(1);
      const current =
        (existing?.settings as Record<string, unknown> | undefined) ?? {};
      settingsPatch = { ...current, ...extra.settings };
    }
    const [row] = await this.db
      .update(businessIntegrations)
      .set({
        status,
        updatedAt: new Date(),
        ...(extra?.nazdikwalaVendorId !== undefined
          ? { nazdikwalaVendorId: extra.nazdikwalaVendorId }
          : {}),
        ...(extra?.lastEventAt !== undefined
          ? { lastEventAt: extra.lastEventAt }
          : {}),
        ...(extra?.lastError !== undefined
          ? { lastError: extra.lastError }
          : {}),
        ...(settingsPatch ? { settings: settingsPatch } : {}),
      })
      .where(eq(businessIntegrations.integrationId, integrationId))
      .returning();
    return row ?? null;
  }

  async findByNazdikwalaVendorId(nazdikwalaVendorId: string) {
    const rows = await this.db
      .select()
      .from(businessIntegrations)
      .where(
        and(
          eq(businessIntegrations.nazdikwalaVendorId, nazdikwalaVendorId),
          eq(businessIntegrations.provider, 'nazdikwala'),
        ),
      )
      .orderBy(desc(businessIntegrations.updatedAt))
      .limit(1);
    return rows[0] ?? null;
  }

  async findConnectedVendorConflict(
    nazdikwalaVendorId: string,
    excludeIntegrationId?: string,
  ) {
    const conditions = [
      eq(businessIntegrations.nazdikwalaVendorId, nazdikwalaVendorId),
      eq(businessIntegrations.status, 'connected'),
    ];
    const rows = await this.db
      .select()
      .from(businessIntegrations)
      .where(and(...conditions))
      .limit(1);
    const row = rows[0];
    if (!row) {
      return null;
    }
    if (excludeIntegrationId && row.integrationId === excludeIntegrationId) {
      return null;
    }
    return row;
  }

  async insertChallenge(input: {
    linkChallengeId: string;
    businessId: string;
    integrationId: string;
    codeHash: string;
    codeLookupHash: string;
    expiresAt: Date;
    maxAttempts: number;
  }) {
    const [row] = await this.db
      .insert(integrationLinkChallenges)
      .values({
        linkChallengeId: input.linkChallengeId,
        businessId: input.businessId,
        integrationId: input.integrationId,
        codeHash: input.codeHash,
        codeLookupHash: input.codeLookupHash,
        expiresAt: input.expiresAt,
        maxAttempts: input.maxAttempts,
      })
      .returning();
    if (!row) {
      throw new Error('Failed to insert link challenge');
    }
    return row;
  }

  async findActiveChallengesByCodeLookupHash(codeLookupHash: string) {
    const now = new Date();
    return this.db
      .select()
      .from(integrationLinkChallenges)
      .where(
        and(
          eq(integrationLinkChallenges.codeLookupHash, codeLookupHash),
          isNull(integrationLinkChallenges.consumedAt),
          isNull(integrationLinkChallenges.invalidatedAt),
          gt(integrationLinkChallenges.expiresAt, now),
        ),
      );
  }

  async findBusinessDisplayName(businessId: string) {
    const [row] = await this.db
      .select({ name: businesses.name })
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    return row?.name ?? null;
  }

  async findBusinessBranding(businessId: string) {
    const [row] = await this.db
      .select({
        name: businesses.name,
        logoUrl: businesses.logoUrl,
        logoMediaAssetId: businesses.logoMediaAssetId,
      })
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    return row ?? null;
  }

  async findChallenge(linkChallengeId: string) {
    const [row] = await this.db
      .select()
      .from(integrationLinkChallenges)
      .where(eq(integrationLinkChallenges.linkChallengeId, linkChallengeId))
      .limit(1);
    return row ?? null;
  }

  async incrementChallengeAttempts(
    linkChallengeId: string,
    invalidate: boolean,
  ) {
    await this.db
      .update(integrationLinkChallenges)
      .set({
        verificationAttemptCount: sql`${integrationLinkChallenges.verificationAttemptCount} + 1`,
        ...(invalidate ? { invalidatedAt: new Date() } : {}),
      })
      .where(eq(integrationLinkChallenges.linkChallengeId, linkChallengeId));
  }

  async consumeChallenge(linkChallengeId: string) {
    await this.db
      .update(integrationLinkChallenges)
      .set({ consumedAt: new Date() })
      .where(eq(integrationLinkChallenges.linkChallengeId, linkChallengeId));
  }

  async insertAuthorizationCode(input: {
    businessId: string;
    integrationId: string;
    nazdikwalaVendorId: string;
    linkChallengeId: string;
    codeHash: string;
    expiresAt: Date;
  }) {
    const [row] = await this.db
      .insert(integrationAuthorizationCodes)
      .values(input)
      .returning();
    return row;
  }

  async findAuthorizationCodeByHash(codeHash: string) {
    const [row] = await this.db
      .select()
      .from(integrationAuthorizationCodes)
      .where(eq(integrationAuthorizationCodes.codeHash, codeHash))
      .limit(1);
    return row ?? null;
  }

  async consumeAuthorizationCode(id: string, reason?: string) {
    await this.db
      .update(integrationAuthorizationCodes)
      .set({
        consumedAt: new Date(),
        ...(reason ? { invalidationReason: reason } : {}),
      })
      .where(eq(integrationAuthorizationCodes.id, id));
  }

  async invalidatePendingAuthorizationCodes(
    integrationId: string,
    reason: string,
  ) {
    await this.db
      .update(integrationAuthorizationCodes)
      .set({
        consumedAt: new Date(),
        invalidationReason: reason,
      })
      .where(
        and(
          eq(integrationAuthorizationCodes.integrationId, integrationId),
          isNull(integrationAuthorizationCodes.consumedAt),
        ),
      );
  }

  async insertPartnerCredential(input: {
    integrationId: string;
    secretCiphertext: string;
    keyVersion: number;
    status: 'active' | 'rotating' | 'revoked';
    credentialRole?: 'verify_inbound' | 'sign_outbound';
    graceExpiresAt?: Date | null;
  }) {
    const [row] = await this.db
      .insert(integrationPartnerCredentials)
      .values({
        integrationId: input.integrationId,
        secretCiphertext: input.secretCiphertext,
        keyVersion: input.keyVersion,
        credentialRole: input.credentialRole ?? 'verify_inbound',
        status: input.status,
        graceExpiresAt: input.graceExpiresAt ?? null,
      })
      .returning();
    if (!row) {
      throw new Error('Failed to insert partner credential');
    }
    return row;
  }

  async revokeAllCredentials(integrationId: string) {
    await this.db
      .update(integrationPartnerCredentials)
      .set({
        status: 'revoked',
        revokedAt: new Date(),
        graceExpiresAt: null,
      })
      .where(
        and(
          eq(integrationPartnerCredentials.integrationId, integrationId),
          inArray(integrationPartnerCredentials.status, ['active', 'rotating']),
        ),
      );
  }

  async listVerifiableCredentials(integrationId: string, now: Date) {
    return this.db
      .select()
      .from(integrationPartnerCredentials)
      .where(
        and(
          eq(integrationPartnerCredentials.integrationId, integrationId),
          eq(integrationPartnerCredentials.credentialRole, 'verify_inbound'),
          or(
            eq(integrationPartnerCredentials.status, 'active'),
            and(
              eq(integrationPartnerCredentials.status, 'rotating'),
              gt(integrationPartnerCredentials.graceExpiresAt, now),
            ),
          ),
        ),
      );
  }

  async listSignOutboundCredentials(integrationId: string, now: Date) {
    return this.db
      .select()
      .from(integrationPartnerCredentials)
      .where(
        and(
          eq(integrationPartnerCredentials.integrationId, integrationId),
          eq(integrationPartnerCredentials.credentialRole, 'sign_outbound'),
          or(
            eq(integrationPartnerCredentials.status, 'active'),
            and(
              eq(integrationPartnerCredentials.status, 'rotating'),
              gt(integrationPartnerCredentials.graceExpiresAt, now),
            ),
          ),
        ),
      );
  }

  /**
   * Rotation replaces only the key Nazdik Wala signs with. The `sign_outbound`
   * key came from Nazdik Wala and has no replacement here, so it must not expire.
   */
  async markOtherCredentialsRotating(
    integrationId: string,
    keepCredentialId: string,
    graceExpiresAt: Date,
  ) {
    await this.db
      .update(integrationPartnerCredentials)
      .set({
        status: 'rotating',
        graceExpiresAt,
      })
      .where(
        and(
          eq(integrationPartnerCredentials.integrationId, integrationId),
          eq(integrationPartnerCredentials.credentialRole, 'verify_inbound'),
          sql`${integrationPartnerCredentials.id} <> ${keepCredentialId}`,
          inArray(integrationPartnerCredentials.status, ['active', 'rotating']),
        ),
      );
  }

  async markCredentialsRotatingRevokedExcept(
    integrationId: string,
    keepCredentialId: string,
  ) {
    await this.db
      .update(integrationPartnerCredentials)
      .set({
        status: 'revoked',
        revokedAt: new Date(),
        graceExpiresAt: null,
      })
      .where(
        and(
          eq(integrationPartnerCredentials.integrationId, integrationId),
          sql`${integrationPartnerCredentials.id} <> ${keepCredentialId}`,
          inArray(integrationPartnerCredentials.status, ['active', 'rotating']),
        ),
      );
  }

  async insertNonce(integrationId: string, nonce: string): Promise<boolean> {
    const inserted = await this.db
      .insert(integrationRequestNonces)
      .values({
        integrationId,
        nonce,
      })
      .onConflictDoNothing()
      .returning({ nonce: integrationRequestNonces.nonce });
    return inserted.length > 0;
  }

  async tryInsertInboundEvent(input: {
    integrationId: string;
    eventId: string;
    eventType: string;
  }): Promise<boolean> {
    const inserted = await this.db
      .insert(integrationInboundEvents)
      .values({
        integrationId: input.integrationId,
        eventId: input.eventId,
        eventType: input.eventType,
      })
      .onConflictDoNothing()
      .returning({ eventId: integrationInboundEvents.eventId });
    return inserted.length > 0;
  }

  async findOnlineOrder(businessId: string, externalOrderId: string) {
    const [row] = await this.db
      .select()
      .from(onlineOrders)
      .where(
        and(
          eq(onlineOrders.businessId, businessId),
          eq(onlineOrders.externalOrderId, externalOrderId),
        ),
      )
      .limit(1);
    return row ?? null;
  }

  async upsertOnlineOrder(input: {
    businessId: string;
    externalOrderId: string;
    status: 'pending' | 'accepted' | 'rejected' | 'completed';
    totalAmount: string;
    orderPayload: Record<string, unknown>;
    partyId?: string | null;
    salesDocumentId?: string | null;
  }) {
    const existing = await this.findOnlineOrder(
      input.businessId,
      input.externalOrderId,
    );
    if (existing) {
      const [row] = await this.db
        .update(onlineOrders)
        .set({
          status: input.status,
          totalAmount: input.totalAmount,
          orderPayload: input.orderPayload,
          partyId: input.partyId ?? existing.partyId,
          salesDocumentId:
            input.salesDocumentId ?? existing.salesDocumentId ?? null,
          updatedAt: new Date(),
        })
        .where(eq(onlineOrders.id, existing.id))
        .returning();
      return row!;
    }
    const [row] = await this.db
      .insert(onlineOrders)
      .values({
        businessId: input.businessId,
        externalOrderId: input.externalOrderId,
        status: input.status,
        totalAmount: input.totalAmount,
        orderPayload: input.orderPayload,
        partyId: input.partyId ?? null,
        salesDocumentId: input.salesDocumentId ?? null,
      })
      .onConflictDoNothing({
        target: [onlineOrders.businessId, onlineOrders.externalOrderId],
      })
      .returning();
    // Null: another delivery of this order inserted it in the meantime.
    return row ?? null;
  }

  async findOnlineOrderById(businessId: string, onlineOrderId: string) {
    const [row] = await this.db
      .select()
      .from(onlineOrders)
      .where(
        and(
          eq(onlineOrders.businessId, businessId),
          eq(onlineOrders.id, onlineOrderId),
        ),
      )
      .limit(1);
    return row ?? null;
  }

  async listOnlineOrders(businessId: string, status?: string) {
    const filters = [eq(onlineOrders.businessId, businessId)];
    if (status) {
      filters.push(
        eq(
          onlineOrders.status,
          status as typeof onlineOrders.$inferSelect.status,
        ),
      );
    }
    return this.db
      .select()
      .from(onlineOrders)
      .where(and(...filters))
      .orderBy(desc(onlineOrders.receivedAt))
      .limit(100);
  }

  async updateOnlineOrder(
    businessId: string,
    onlineOrderId: string,
    patch: Partial<typeof onlineOrders.$inferInsert>,
  ) {
    const [row] = await this.db
      .update(onlineOrders)
      .set({ ...patch, updatedAt: new Date() })
      .where(
        and(
          eq(onlineOrders.businessId, businessId),
          eq(onlineOrders.id, onlineOrderId),
        ),
      )
      .returning();
    return row ?? null;
  }
}
