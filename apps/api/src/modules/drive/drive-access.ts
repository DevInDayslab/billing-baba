import { and, eq, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { driveAccessGrants } from '../../db/schema/whatsapp/tables';
import { AppError } from '../../shared/errors/app-error';
import type { DriveScope } from './drive.types';

export type DriveMember = {
  accountId: string;
  name: string;
  phone: string;
  role: string;
  hasAccess: boolean;
};

/** Persistence for who may use a business's Drive besides its owner. */
export interface DriveAccessStore {
  hasGrant(businessId: string, accountId: string): Promise<boolean>;
  setGrant(
    businessId: string,
    accountId: string,
    grantedBy: string,
    enabled: boolean,
  ): Promise<void>;
  /** Active collaborator or staff user of the business (never the owner). */
  isActiveMember(businessId: string, accountId: string): Promise<boolean>;
  listMembers(businessId: string): Promise<DriveMember[]>;
}

type Entitlements = {
  resolveOwnerAccountIdForBusiness(businessId: string): Promise<string | null>;
  assertBusinessOperational(
    businessId: string,
    accountId: string,
  ): Promise<void>;
};

type Who = { accountId: string; businessId: string };

/**
 * Drive belongs to the business owner (their files, their 2 GB). The owner can
 * let individual members use the same Drive. Every app request goes through
 * resolve(), which also requires an active plan for the business.
 */
export class DriveAccessService {
  constructor(
    private readonly store: DriveAccessStore,
    private readonly entitlements: Entitlements,
  ) {}

  private async owner(businessId: string): Promise<string> {
    const owner =
      await this.entitlements.resolveOwnerAccountIdForBusiness(businessId);
    if (!owner)
      throw new AppError('BUSINESS_NOT_FOUND', 'Business not found', 404);
    return owner;
  }

  async resolve(who: Who): Promise<{ scope: DriveScope; isOwner: boolean }> {
    const owner = await this.owner(who.businessId);
    await this.entitlements.assertBusinessOperational(
      who.businessId,
      who.accountId,
    );
    const isOwner = owner === who.accountId;
    if (!isOwner && !(await this.store.hasGrant(who.businessId, who.accountId)))
      throw new AppError(
        'DRIVE_ACCESS_DENIED',
        'Ask the business owner for Drive access',
        403,
      );
    return { scope: { accountId: owner, businessId: who.businessId }, isOwner };
  }

  /** What the app shows: never throws for a missing plan or access. */
  async status(
    who: Who,
  ): Promise<{ licensed: boolean; hasAccess: boolean; isOwner: boolean }> {
    const owner = await this.owner(who.businessId);
    const isOwner = owner === who.accountId;
    let licensed = true;
    try {
      await this.entitlements.assertBusinessOperational(
        who.businessId,
        who.accountId,
      );
    } catch {
      licensed = false;
    }
    const hasAccess =
      isOwner || (await this.store.hasGrant(who.businessId, who.accountId));
    return { licensed, hasAccess, isOwner };
  }

  private async assertOwner(who: Who): Promise<void> {
    if ((await this.owner(who.businessId)) !== who.accountId)
      throw new AppError(
        'FORBIDDEN',
        'Only the business owner can manage Drive access',
        403,
      );
  }

  async listMembers(who: Who): Promise<DriveMember[]> {
    await this.assertOwner(who);
    return this.store.listMembers(who.businessId);
  }

  async setAccess(
    who: Who,
    memberAccountId: string,
    enabled: boolean,
  ): Promise<void> {
    await this.assertOwner(who);
    if (!(await this.store.isActiveMember(who.businessId, memberAccountId)))
      throw new AppError('NOT_FOUND', 'This person is not in your business', 404);
    await this.store.setGrant(
      who.businessId,
      memberAccountId,
      who.accountId,
      enabled,
    );
  }
}

type Row = Record<string, unknown>;
const rows = (r: unknown): Row[] =>
  Array.isArray(r) ? (r as Row[]) : ((r as { rows?: Row[] }).rows ?? []);

/** Members are active collaborators (company_members) and staff users of the business. */
const MEMBERS = (businessId: string) => sql`
  select m.account_id, m.role::text as role from company_members m
   where m.company_id = ${businessId}::uuid and m.status = 'active'
  union
  select u.account_id, u.role::text as role from users u
   where u.business_id = ${businessId}::uuid and u.is_active and not u.is_deleted
     and u.role <> 'owner' and u.account_id is not null`;

export class DbDriveAccessStore implements DriveAccessStore {
  constructor(private readonly db: Database) {}

  async hasGrant(businessId: string, accountId: string): Promise<boolean> {
    const [row] = await this.db
      .select({ id: driveAccessGrants.id })
      .from(driveAccessGrants)
      .where(
        and(
          eq(driveAccessGrants.businessId, businessId),
          eq(driveAccessGrants.accountId, accountId),
        ),
      )
      .limit(1);
    return Boolean(row);
  }

  async setGrant(
    businessId: string,
    accountId: string,
    grantedBy: string,
    enabled: boolean,
  ): Promise<void> {
    if (enabled) {
      await this.db
        .insert(driveAccessGrants)
        .values({ businessId, accountId, grantedBy })
        .onConflictDoNothing();
      return;
    }
    await this.db
      .delete(driveAccessGrants)
      .where(
        and(
          eq(driveAccessGrants.businessId, businessId),
          eq(driveAccessGrants.accountId, accountId),
        ),
      );
  }

  async isActiveMember(businessId: string, accountId: string): Promise<boolean> {
    const found = rows(
      await this.db.execute(
        sql`select 1 from (${MEMBERS(businessId)}) x where x.account_id = ${accountId}::uuid limit 1`,
      ),
    );
    return found.length > 0;
  }

  async listMembers(businessId: string): Promise<DriveMember[]> {
    const list = rows(
      await this.db.execute(sql`
        select x.account_id, max(x.role) as role, a.name, a.phone,
               exists(select 1 from drive_access_grants g
                       where g.business_id = ${businessId}::uuid and g.account_id = x.account_id) as has_access
          from (${MEMBERS(businessId)}) x
          join accounts a on a.id = x.account_id
         group by x.account_id, a.name, a.phone
         order by a.name nulls last`),
    );
    return list.map((r) => ({
      accountId: String(r.account_id),
      name: (r.name as string | null) ?? '',
      phone: String(r.phone ?? ''),
      role: String(r.role ?? 'staff'),
      hasAccess: Boolean(r.has_access),
    }));
  }
}
