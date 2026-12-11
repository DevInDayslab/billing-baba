import {
  and,
  eq,
  exists,
  gt,
  gte,
  isNotNull,
  isNull,
  lte,
  sql,
} from 'drizzle-orm';
import type { Database } from '../../db/client';
import { businesses } from '../../db/schema/business/tables';
import { companyMembers } from '../../db/schema/collaboration/tables';
import {
  accounts,
  deletedAccountSessions,
  deviceTrustTokens,
  refreshTokens,
  users,
} from '../../db/schema/identity/tables';
import { categories, godowns } from '../../db/schema/inventory/tables';
import { expenseCategories } from '../../db/schema/purchases/tables';
import {
  DEV_BUSINESS_ADDRESS,
  DEV_BUSINESS_GSTIN,
  DEV_BUSINESS_NAME,
  DEV_BUSINESS_PHONE,
  DEV_BUSINESS_STATE_CODE,
} from '../../shared/dev-demo.constants';
import { SYSTEM_EXPENSE_CATEGORIES } from '../purchases/expense-category.constants';
import { ensureSystemExpenseCategories } from '../purchases/expense-sync.service';
import { type PurgedStorageObject, purgeAccountData } from './account-purge';
import type { AccountRecord, BusinessMembership } from './auth.types';
import { phoneLookupVariants, toAccountPhone } from './msg91-widget.service';

export class AuthRepository {
  constructor(private readonly db: Database) {}

  async findAccountByPhone(phone: string): Promise<AccountRecord | null> {
    const [row] = await this.db
      .select({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      })
      .from(accounts)
      .where(eq(accounts.phone, phone))
      .limit(1);

    return row ?? null;
  }

  private accountSelectFields() {
    return {
      id: accounts.id,
      phone: accounts.phone,
      name: accounts.name,
      email: accounts.email,
      avatarUrl: accounts.avatarUrl,
      avatarMediaAssetId: accounts.avatarMediaAssetId,
      timezone: accounts.timezone,
      language: accounts.language,
      createdAt: accounts.createdAt,
      updatedAt: accounts.updatedAt,
    };
  }

  async findAccountForLoginMobile(
    tenDigit: string,
  ): Promise<AccountRecord | null> {
    const canonical = toAccountPhone(tenDigit);
    const variants = Array.from(
      new Set([...phoneLookupVariants(tenDigit), canonical]),
    );
    for (const variant of variants) {
      const found = await this.findAccountByPhone(variant);
      if (found) return found;
    }

    const legacyRows = await this.db
      .select(this.accountSelectFields())
      .from(accounts)
      .where(
        and(
          eq(accounts.name, tenDigit),
          exists(
            this.db
              .select({ one: sql`1` })
              .from(users)
              .where(
                and(
                  eq(users.accountId, accounts.id),
                  eq(users.isDeleted, false),
                ),
              ),
          ),
        ),
      )
      .limit(2);

    if (legacyRows.length === 1) {
      return legacyRows[0] ?? null;
    }

    return null;
  }

  async removeEmptyAccountWithPhone(phone: string): Promise<void> {
    const emptyAccounts = await this.db
      .select({ id: accounts.id })
      .from(accounts)
      .where(
        and(
          eq(accounts.phone, phone),
          sql`not exists (select 1 from ${users} u where u.account_id = ${accounts.id})`,
        ),
      );

    for (const row of emptyAccounts) {
      await this.db
        .delete(refreshTokens)
        .where(eq(refreshTokens.accountId, row.id));
      await this.db
        .delete(deviceTrustTokens)
        .where(eq(deviceTrustTokens.accountId, row.id));
      await this.db.delete(accounts).where(eq(accounts.id, row.id));
    }
  }

  async updateAccountPhone(
    accountId: string,
    phone: string,
  ): Promise<AccountRecord> {
    const [row] = await this.db
      .update(accounts)
      .set({ phone, updatedAt: new Date() })
      .where(eq(accounts.id, accountId))
      .returning(this.accountSelectFields());

    if (!row) {
      throw new Error('Failed to update account phone');
    }

    return row;
  }

  async createAccount(phone: string, name?: string): Promise<AccountRecord> {
    const [row] = await this.db
      .insert(accounts)
      .values({ phone, name: name ?? null })
      .returning({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      });

    if (!row) {
      throw new Error('Failed to create account');
    }

    return row;
  }

  async updateAccountName(
    accountId: string,
    name: string,
  ): Promise<AccountRecord> {
    const [row] = await this.db
      .update(accounts)
      .set({ name, updatedAt: new Date() })
      .where(eq(accounts.id, accountId))
      .returning({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      });

    if (!row) {
      throw new Error('Failed to update account');
    }

    return row;
  }

  async createBusinessWithOwner(input: {
    accountId: string;
    businessName: string;
    ownerName: string;
    phone: string;
  }): Promise<BusinessMembership> {
    return this.db.transaction(async (tx) => {
      // GSTINs are unique. The demo one may already be taken (dev and review
      // logins share these defaults), which must not block signing in.
      const demoGstinFree =
        input.businessName === DEV_BUSINESS_NAME &&
        (
          await tx
            .select({ id: businesses.id })
            .from(businesses)
            .where(eq(businesses.gstin, DEV_BUSINESS_GSTIN))
            .limit(1)
        ).length === 0;
      const [business] = await tx
        .insert(businesses)
        .values({
          name: input.businessName,
          stateCode: DEV_BUSINESS_STATE_CODE,
          valuationMethod: 'average',
          gstin: demoGstinFree ? DEV_BUSINESS_GSTIN : null,
          phone:
            input.businessName === DEV_BUSINESS_NAME
              ? DEV_BUSINESS_PHONE
              : input.phone,
          address:
            input.businessName === DEV_BUSINESS_NAME
              ? DEV_BUSINESS_ADDRESS
              : null,
        })
        .returning({
          id: businesses.id,
          name: businesses.name,
          gstin: businesses.gstin,
        });

      if (!business) {
        throw new Error('Failed to create business');
      }

      const [user] = await tx
        .insert(users)
        .values({
          businessId: business.id,
          accountId: input.accountId,
          name: input.ownerName,
          phone: input.phone,
          role: 'owner',
        })
        .returning({ id: users.id, role: users.role });

      if (!user) {
        throw new Error('Failed to create owner user');
      }

      await tx.insert(godowns).values({
        businessId: business.id,
        name: 'Main Warehouse',
        isDefault: true,
      });

      await tx.insert(categories).values([
        { businessId: business.id, name: 'General' },
        { businessId: business.id, name: 'Services' },
      ]);

      await tx.insert(expenseCategories).values(
        SYSTEM_EXPENSE_CATEGORIES.map((category) => ({
          businessId: business.id,
          name: category.name,
          categoryType: category.categoryType,
          isSystem: true,
        })),
      );

      return {
        userId: user.id,
        businessId: business.id,
        businessName: business.name,
        role: user.role,
        gstin: business.gstin,
      };
    });
  }

  async ensureInventorySeeds(businessId: string): Promise<void> {
    const activeGodowns = await this.db
      .select({ id: godowns.id, isDefault: godowns.isDefault })
      .from(godowns)
      .where(
        and(eq(godowns.businessId, businessId), eq(godowns.isDeleted, false)),
      );

    if (activeGodowns.length === 0) {
      await this.db.insert(godowns).values({
        businessId,
        name: 'Main Warehouse',
        isDefault: true,
      });
    } else if (!activeGodowns.some((row) => row.isDefault)) {
      const firstGodown = activeGodowns[0];
      if (firstGodown) {
        await this.db
          .update(godowns)
          .set({
            isDefault: true,
            updatedAt: new Date(),
            syncVersion: sql`${godowns.syncVersion} + 1`,
          })
          .where(eq(godowns.id, firstGodown.id));
      }
    }

    const [category] = await this.db
      .select({ id: categories.id })
      .from(categories)
      .where(
        and(
          eq(categories.businessId, businessId),
          eq(categories.isDeleted, false),
        ),
      )
      .limit(1);

    if (!category) {
      await this.db.insert(categories).values([
        { businessId, name: 'General' },
        { businessId, name: 'Services' },
      ]);
    }

    await ensureSystemExpenseCategories(this.db, businessId);
  }

  async findMembershipsByAccountId(
    accountId: string,
  ): Promise<BusinessMembership[]> {
    const rows = await this.db
      .select({
        userId: users.id,
        businessId: businesses.id,
        businessName: businesses.name,
        role: users.role,
        gstin: businesses.gstin,
      })
      .from(users)
      .innerJoin(businesses, eq(users.businessId, businesses.id))
      .where(
        and(
          eq(users.accountId, accountId),
          eq(users.isActive, true),
          eq(users.isDeleted, false),
          eq(businesses.isDeleted, false),
        ),
      );

    return rows.map((row) => ({
      userId: row.userId,
      businessId: row.businessId,
      businessName: row.businessName,
      role: row.role,
      gstin: row.gstin,
    }));
  }

  /**
   * True when the account has ever belonged to a company, including deleted or
   * left ones.
   */
  async hasCompanyHistory(accountId: string): Promise<boolean> {
    const [owned] = await this.db
      .select({ id: users.id })
      .from(users)
      .where(eq(users.accountId, accountId))
      .limit(1);
    if (owned) return true;

    const [shared] = await this.db
      .select({ id: companyMembers.id })
      .from(companyMembers)
      .where(eq(companyMembers.accountId, accountId))
      .limit(1);
    return Boolean(shared);
  }

  async findAccountById(accountId: string): Promise<AccountRecord | null> {
    const [row] = await this.db
      .select({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);

    return row ?? null;
  }

  async ensureAccountProfile(
    accountId: string,
    phone: string,
  ): Promise<AccountRecord> {
    const existing = await this.findAccountById(accountId);
    if (!existing) {
      throw new Error('Account not found');
    }

    const displayName = existing.name ?? phone.slice(-10);

    const [row] = await this.db
      .update(accounts)
      .set({
        name: displayName,
        timezone: existing.timezone || 'Asia/Kolkata',
        language: existing.language || 'en',
        updatedAt: new Date(),
      })
      .where(eq(accounts.id, accountId))
      .returning({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      });

    if (!row) {
      throw new Error('Failed to ensure account profile');
    }

    return row;
  }

  async createRefreshToken(input: {
    accountId: string;
    userId?: string;
    tokenHash: string;
    expiresAt: Date;
  }): Promise<void> {
    await this.db.insert(refreshTokens).values({
      accountId: input.accountId,
      userId: input.userId ?? null,
      tokenHash: input.tokenHash,
      expiresAt: input.expiresAt,
    });
  }

  async findRefreshTokenByHash(tokenHash: string) {
    const [row] = await this.db
      .select()
      .from(refreshTokens)
      .where(
        and(
          eq(refreshTokens.tokenHash, tokenHash),
          isNull(refreshTokens.revokedAt),
        ),
      )
      .limit(1);

    return row ?? null;
  }

  /** True when [tokenHash] belonged to an account that has since been deleted. */
  async isDeletedAccountSession(tokenHash: string): Promise<boolean> {
    const [row] = await this.db
      .select({ tokenHash: deletedAccountSessions.tokenHash })
      .from(deletedAccountSessions)
      .where(eq(deletedAccountSessions.tokenHash, tokenHash))
      .limit(1);
    return row != null;
  }

  /**
   * True when [tokenHash] was signed out because its account asked to be
   * deleted (and the deletion is still pending).
   */
  async isSessionEndedByDeletionRequest(tokenHash: string): Promise<boolean> {
    const [row] = await this.db
      .select({ id: refreshTokens.id })
      .from(refreshTokens)
      .innerJoin(accounts, eq(accounts.id, refreshTokens.accountId))
      .where(
        and(
          eq(refreshTokens.tokenHash, tokenHash),
          isNotNull(accounts.scheduledDeletionAt),
          isNotNull(accounts.deletionRequestedAt),
          gte(refreshTokens.revokedAt, accounts.deletionRequestedAt),
        ),
      )
      .limit(1);
    return row != null;
  }

  /**
   * Signs the account out everywhere: revokes every refresh token and every
   * remembered device, so getting back in needs a new OTP sign-in.
   */
  async revokeAllSessions(accountId: string, now = new Date()): Promise<void> {
    await this.db
      .update(refreshTokens)
      .set({ revokedAt: now })
      .where(
        and(
          eq(refreshTokens.accountId, accountId),
          isNull(refreshTokens.revokedAt),
        ),
      );
    await this.db
      .update(deviceTrustTokens)
      .set({ revokedAt: now })
      .where(
        and(
          eq(deviceTrustTokens.accountId, accountId),
          isNull(deviceTrustTokens.revokedAt),
        ),
      );
  }

  async revokeRefreshToken(tokenHash: string): Promise<void> {
    await this.db
      .update(refreshTokens)
      .set({ revokedAt: new Date() })
      .where(eq(refreshTokens.tokenHash, tokenHash));
  }

  async revokeRefreshTokenById(id: string): Promise<void> {
    await this.db
      .update(refreshTokens)
      .set({ revokedAt: new Date() })
      .where(eq(refreshTokens.id, id));
  }

  async createDeviceTrustToken(input: {
    accountId: string;
    phone: string;
    deviceId: string;
    tokenHash: string;
    expiresAt: Date;
  }): Promise<void> {
    await this.db.insert(deviceTrustTokens).values({
      accountId: input.accountId,
      phone: input.phone,
      deviceId: input.deviceId,
      tokenHash: input.tokenHash,
      expiresAt: input.expiresAt,
    });
  }

  async findValidDeviceTrustToken(input: {
    tokenHash: string;
    deviceId: string;
  }) {
    const [row] = await this.db
      .select()
      .from(deviceTrustTokens)
      .where(
        and(
          eq(deviceTrustTokens.tokenHash, input.tokenHash),
          eq(deviceTrustTokens.deviceId, input.deviceId),
          isNull(deviceTrustTokens.revokedAt),
          gt(deviceTrustTokens.expiresAt, new Date()),
        ),
      )
      .limit(1);

    return row ?? null;
  }

  async revokeDeviceTrustForDevice(
    accountId: string,
    deviceId: string,
  ): Promise<void> {
    await this.db
      .update(deviceTrustTokens)
      .set({ revokedAt: new Date() })
      .where(
        and(
          eq(deviceTrustTokens.accountId, accountId),
          eq(deviceTrustTokens.deviceId, deviceId),
          isNull(deviceTrustTokens.revokedAt),
        ),
      );
  }

  async getAvatarMediaAssetId(accountId: string): Promise<string | null> {
    const [row] = await this.db
      .select({ avatarMediaAssetId: accounts.avatarMediaAssetId })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);

    return row?.avatarMediaAssetId ?? null;
  }

  async bindAvatarAsset(
    accountId: string,
    assetId: string,
    url: string,
  ): Promise<void> {
    await this.db
      .update(accounts)
      .set({
        avatarMediaAssetId: assetId,
        avatarUrl: url,
        updatedAt: new Date(),
      })
      .where(eq(accounts.id, accountId));
  }

  async clearAvatarAsset(accountId: string): Promise<void> {
    await this.db
      .update(accounts)
      .set({
        avatarMediaAssetId: null,
        avatarUrl: null,
        updatedAt: new Date(),
      })
      .where(eq(accounts.id, accountId));
  }

  async updateAccountContact(input: {
    accountId: string;
    email: string;
    phone: string;
  }): Promise<AccountRecord> {
    const [row] = await this.db
      .update(accounts)
      .set({
        email: input.email,
        phone: input.phone,
        updatedAt: new Date(),
      })
      .where(eq(accounts.id, input.accountId))
      .returning({
        id: accounts.id,
        phone: accounts.phone,
        name: accounts.name,
        email: accounts.email,
        avatarUrl: accounts.avatarUrl,
        avatarMediaAssetId: accounts.avatarMediaAssetId,
        timezone: accounts.timezone,
        language: accounts.language,
        createdAt: accounts.createdAt,
        updatedAt: accounts.updatedAt,
      });

    if (!row) {
      throw new Error('Failed to update account contact');
    }

    return row;
  }

  /** Hard-deletes the account and all data it owns. See account-purge.ts. */
  async purgeAccount(accountId: string): Promise<PurgedStorageObject[]> {
    return this.db.transaction((tx) => purgeAccountData(tx, accountId));
  }

  /** The pending deletion of an account, or null when none is scheduled. */
  async findAccountDeletion(
    accountId: string,
  ): Promise<{ requestedAt: Date | null; scheduledAt: Date } | null> {
    const [row] = await this.db
      .select({
        requestedAt: accounts.deletionRequestedAt,
        scheduledAt: accounts.scheduledDeletionAt,
      })
      .from(accounts)
      .where(eq(accounts.id, accountId))
      .limit(1);
    if (!row?.scheduledAt) return null;
    return { requestedAt: row.requestedAt, scheduledAt: row.scheduledAt };
  }

  /**
   * Schedules the account for deletion at [scheduledAt]. A deletion that is
   * already pending keeps its original date, so asking again cannot push it
   * back or bring it forward. Returns the date that applies.
   */
  async scheduleAccountDeletion(
    accountId: string,
    scheduledAt: Date,
    now = new Date(),
  ): Promise<Date | null> {
    const [updated] = await this.db
      .update(accounts)
      .set({
        deletionRequestedAt: now,
        scheduledDeletionAt: scheduledAt,
        updatedAt: now,
      })
      .where(
        and(eq(accounts.id, accountId), isNull(accounts.scheduledDeletionAt)),
      )
      .returning({ scheduledAt: accounts.scheduledDeletionAt });
    if (updated?.scheduledAt) return updated.scheduledAt;
    return (await this.findAccountDeletion(accountId))?.scheduledAt ?? null;
  }

  /** Cancels a pending deletion. Returns false when none was pending. */
  async cancelAccountDeletion(accountId: string): Promise<boolean> {
    const [updated] = await this.db
      .update(accounts)
      .set({
        deletionRequestedAt: null,
        scheduledDeletionAt: null,
        updatedAt: new Date(),
      })
      .where(
        and(
          eq(accounts.id, accountId),
          isNotNull(accounts.scheduledDeletionAt),
        ),
      )
      .returning({ id: accounts.id });
    return updated != null;
  }

  async findDueAccountDeletionIds(now = new Date()): Promise<string[]> {
    const rows = await this.db
      .select({ id: accounts.id })
      .from(accounts)
      .where(lte(accounts.scheduledDeletionAt, now));
    return rows.map((row) => row.id);
  }

  /**
   * Erases the account if its deletion is still due. Returns the uploaded
   * files left to remove, or null when there was nothing to do (e.g. the
   * deletion was cancelled in the meantime).
   */
  async purgeAccountIfDue(
    accountId: string,
    now = new Date(),
  ): Promise<PurgedStorageObject[] | null> {
    return this.db.transaction(async (tx) => {
      // Locked so that a cancel cannot land while the data is being erased.
      const [due] = await tx
        .select({ id: accounts.id })
        .from(accounts)
        .where(
          and(
            eq(accounts.id, accountId),
            lte(accounts.scheduledDeletionAt, now),
          ),
        )
        .for('update');
      return due ? purgeAccountData(tx, accountId) : null;
    });
  }
}
