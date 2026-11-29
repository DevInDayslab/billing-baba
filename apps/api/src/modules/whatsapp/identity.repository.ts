import { and, eq } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { accounts } from '../../db/schema/identity/tables';
import { waIdentities } from '../../db/schema/whatsapp/tables';
import { AccountEntitlementService } from '../../shared/entitlements/account-entitlement.service';
import { AuthRepository } from '../auth/auth.repository';
import { phoneLookupVariants } from '../auth/msg91-widget.service';
import type { IdentityStore } from './identity';

export class IdentityRepository implements IdentityStore {
  private readonly auth: AuthRepository;
  private readonly entitlements: AccountEntitlementService;

  constructor(private readonly db: Database) {
    this.auth = new AuthRepository(db);
    this.entitlements = new AccountEntitlementService(db);
  }

  async findAccountIdByPhone(phoneE164: string): Promise<string | null> {
    // Accounts store phones as 91XXXXXXXXXX; WhatsApp gives +91XXXXXXXXXX.
    for (const variant of phoneLookupVariants(phoneE164)) {
      const [row] = await this.db
        .select({ id: accounts.id })
        .from(accounts)
        .where(eq(accounts.phone, variant))
        .limit(1);
      if (row) return row.id;
    }
    return null;
  }

  async findActiveIdentity(phoneE164: string) {
    const [row] = await this.db
      .select({
        accountId: waIdentities.accountId,
        activeBusinessId: waIdentities.activeBusinessId,
      })
      .from(waIdentities)
      .where(
        and(
          eq(waIdentities.phoneE164, phoneE164),
          eq(waIdentities.status, 'active'),
        ),
      )
      .limit(1);
    return row ?? null;
  }

  async activateIdentity(phoneE164: string, accountId: string) {
    await this.db.transaction(async (tx) => {
      await tx
        .update(waIdentities)
        .set({
          status: 'revoked',
          revokedAt: new Date(),
          updatedAt: new Date(),
        })
        .where(
          and(
            eq(waIdentities.phoneE164, phoneE164),
            eq(waIdentities.status, 'active'),
          ),
        );
      await tx.insert(waIdentities).values({ phoneE164, accountId });
    });
  }

  async hasRevokedIdentity(phoneE164: string) {
    const [row] = await this.db
      .select({ id: waIdentities.id })
      .from(waIdentities)
      .where(
        and(
          eq(waIdentities.phoneE164, phoneE164),
          eq(waIdentities.status, 'revoked'),
        ),
      )
      .limit(1);
    return Boolean(row);
  }

  async revokeIdentity(phoneE164: string) {
    await this.db
      .update(waIdentities)
      .set({ status: 'revoked', revokedAt: new Date(), updatedAt: new Date() })
      .where(
        and(
          eq(waIdentities.phoneE164, phoneE164),
          eq(waIdentities.status, 'active'),
        ),
      );
  }

  async setActiveBusiness(phoneE164: string, businessId: string) {
    await this.db
      .update(waIdentities)
      .set({ activeBusinessId: businessId, updatedAt: new Date() })
      .where(
        and(
          eq(waIdentities.phoneE164, phoneE164),
          eq(waIdentities.status, 'active'),
        ),
      );
  }

  async listOwnedBusinesses(accountId: string) {
    const memberships = await this.auth.findMembershipsByAccountId(accountId);
    return memberships
      .filter((m) => m.role === 'owner')
      .map((m) => ({ id: m.businessId, name: m.businessName }));
  }

  async isLicensed(accountId: string) {
    const result = await this.entitlements.getAccountEntitlements(accountId);
    return result.licensed;
  }
}
