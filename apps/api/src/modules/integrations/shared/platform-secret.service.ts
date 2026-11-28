import { and, eq, inArray } from 'drizzle-orm';
import { getDb } from '../../../db/client';
import type { IntegrationConfig } from '../../../config/integration.config';
import { integrationPlatformSecrets } from '../../../db/schema/integrations/tables';
import {
  decryptWithIntegrationKey,
  encryptWithIntegrationKey,
  generatePartnerSecret,
} from './integration-crypto.service';
import { recordIntegrationAudit } from './integration-audit.service';
import { IntegrationErrors } from './integration-errors';

const INBOUND_COUNTERPART = 'nazdikwala' as const;
const DIRECTION_INBOUND = 'inbound' as const;

function dedupeSecrets(secrets: string[]): string[] {
  return [...new Set(secrets.filter((s) => s.length > 0))];
}

export class PlatformSecretService {
  constructor(private readonly integration: IntegrationConfig) {}

  private async revokeExpiredRotatingGrace(
    db: NonNullable<ReturnType<typeof getDb>>,
  ): Promise<void> {
    const now = new Date();
    const rows = await db
      .select()
      .from(integrationPlatformSecrets)
      .where(
        and(
          eq(integrationPlatformSecrets.counterpart, INBOUND_COUNTERPART),
          eq(integrationPlatformSecrets.direction, DIRECTION_INBOUND),
          eq(integrationPlatformSecrets.status, 'rotating'),
        ),
      );
    for (const row of rows) {
      if (row.graceExpiresAt && row.graceExpiresAt.getTime() <= now.getTime()) {
        await db
          .update(integrationPlatformSecrets)
          .set({ status: 'revoked', revokedAt: now, graceExpiresAt: null })
          .where(eq(integrationPlatformSecrets.id, row.id));
      }
    }
  }

  private async listVerifiableRows() {
    const db = getDb();
    if (!db) {
      return [];
    }
    await this.revokeExpiredRotatingGrace(db);
    const now = new Date();
    return db
      .select()
      .from(integrationPlatformSecrets)
      .where(
        and(
          eq(integrationPlatformSecrets.counterpart, INBOUND_COUNTERPART),
          eq(integrationPlatformSecrets.direction, DIRECTION_INBOUND),
          inArray(integrationPlatformSecrets.status, ['active', 'rotating']),
        ),
      )
      .then((rows) =>
        rows.filter(
          (row) =>
            row.status === 'active' ||
            (row.graceExpiresAt !== null && row.graceExpiresAt > now),
        ),
      );
  }

  /** Always includes configured env secret; DB rows extend verification during rotation grace. */
  async getInboundVerificationSecrets(): Promise<string[]> {
    const configured = this.integration.platformSecret;
    const rows = await this.listVerifiableRows();
    const fromDb: string[] = [];
    for (const row of rows) {
      try {
        fromDb.push(
          decryptWithIntegrationKey(
            this.integration.secretEncryptionKey,
            row.secretCiphertext,
          ),
        );
      } catch {
        // Stale rotation row or wrong encryption key — env secret still verifies.
      }
    }
    const merged = dedupeSecrets([configured, ...fromDb]);
    if (merged.length === 0) {
      throw IntegrationErrors.notConfigured();
    }
    return merged;
  }

  /** Signs Billing Baba → Nazdikwala Platform-HMAC (env-configured). */
  getOutboundSigningSecret(): string {
    return this.integration.platformSecret;
  }

  /**
   * Optional: seed encrypted inbound row for rotation overlap tests or legacy migrations.
   * Not required for request verification when INTEGRATION_PLATFORM_SECRET is set.
   */
  async ensureInboundBootstrapped(): Promise<void> {
    const rows = await this.listVerifiableRows();
    if (rows.length > 0) {
      return;
    }
    const db = getDb();
    if (!db) {
      return;
    }
    const ciphertext = encryptWithIntegrationKey(
      this.integration.secretEncryptionKey,
      this.integration.platformSecret,
    );
    await db.insert(integrationPlatformSecrets).values({
      counterpart: INBOUND_COUNTERPART,
      direction: DIRECTION_INBOUND,
      secretCiphertext: ciphertext,
      keyVersion: 1,
      status: 'active',
    });
  }

  async rotateInboundPlatformSecret(input: {
    accountId: string;
    businessId: string;
    integrationId?: string;
  }): Promise<{ platform_secret: string; grace_expires_at: string }> {
    const db = getDb();
    if (!db) {
      throw IntegrationErrors.notConfigured();
    }
    const plaintext = generatePartnerSecret();
    const ciphertext = encryptWithIntegrationKey(
      this.integration.secretEncryptionKey,
      plaintext,
    );
    const graceExpiresAt = new Date(
      Date.now() +
        this.integration.operational.platformSecretGraceHours * 3_600_000,
    );

    await db.transaction(async (tx) => {
      await tx
        .update(integrationPlatformSecrets)
        .set({ status: 'rotating', graceExpiresAt })
        .where(
          and(
            eq(integrationPlatformSecrets.counterpart, INBOUND_COUNTERPART),
            eq(integrationPlatformSecrets.direction, DIRECTION_INBOUND),
            eq(integrationPlatformSecrets.status, 'active'),
          ),
        );

      await tx.insert(integrationPlatformSecrets).values({
        counterpart: INBOUND_COUNTERPART,
        direction: DIRECTION_INBOUND,
        secretCiphertext: ciphertext,
        keyVersion: Math.floor(Date.now() / 1000),
        status: 'active',
      });
    });

    await recordIntegrationAudit({
      integrationId: input.integrationId ?? null,
      businessId: input.businessId,
      eventType: 'integration.platform_secret.rotated',
      actor: 'user_jwt',
      accountId: input.accountId,
      metadata: {
        direction: DIRECTION_INBOUND,
        counterpart: INBOUND_COUNTERPART,
      },
    });

    return {
      platform_secret: plaintext,
      grace_expires_at: graceExpiresAt.toISOString(),
    };
  }
}
