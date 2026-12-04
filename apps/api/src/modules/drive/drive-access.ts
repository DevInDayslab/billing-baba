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
  getAccountEntitlements(
    accountId: string,
  ): Promise<{ licensed: boolean; expiresAt: string | null }>;
};

type Who = { accountId: string; businessId: string };

/** After the owner's plan ends, Drive stays view-only for this many days. */
export const DRIVE_READ_ONLY_GRACE_DAYS = 45;
const DAY_MS = 86_400_000;

/** read: list, search, usage, open. write: upload, delete, manage access. */
export type DriveMode = 'read' | 'write';

type Plan = { licensed: boolean; readOnlyUntil: Date | null };

const formatDay = (d: Date) =>
  d.toLocaleDateString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  });

/**
 * Drive belongs to the business owner (their files, their 2 GB). The owner can
 * let individual members use the same Drive. With an active plan, Drive is
 * fully usable; for DRIVE_READ_ONLY_GRACE_DAYS after the plan expires it is
 * view-only; after that it is locked until the owner renews.
 */
export class DriveAccessService {
  constructor(
    private readonly store: DriveAccessStore,
    private readonly entitlements: Entitlements,
    private readonly now: () => Date = () => new Date(),
  ) {}

  private async owner(businessId: string): Promise<string> {
    const owner =
      await this.entitlements.resolveOwnerAccountIdForBusiness(businessId);
    if (!owner)
      throw new AppError('BUSINESS_NOT_FOUND', 'Business not found', 404);
    return owner;
  }

  /** Licence of the owner, and the end of the view-only window if one is running. */
  private async plan(ownerAccountId: string): Promise<Plan> {
    const e = await this.entitlements.getAccountEntitlements(ownerAccountId);
    if (e.licensed) return { licensed: true, readOnlyUntil: null };
    const expires = e.expiresAt ? Date.parse(e.expiresAt) : Number.NaN;
    if (Number.isNaN(expires)) return { licensed: false, readOnlyUntil: null };
    const until = new Date(expires + DRIVE_READ_ONLY_GRACE_DAYS * DAY_MS);
    return {
      licensed: false,
      readOnlyUntil: until.getTime() > this.now().getTime() ? until : null,
    };
  }

  private assertPlanAllows(plan: Plan, mode: DriveMode): void {
    if (plan.licensed) return;
    if (plan.readOnlyUntil && mode === 'read') return;
    if (plan.readOnlyUntil)
      throw new AppError(
        'DRIVE_READ_ONLY',
        `Your plan has ended. Drive is view-only until ${formatDay(plan.readOnlyUntil)}. Renew to upload, share or delete files.`,
        403,
      );
    throw new AppError(
      'LICENSE_REQUIRED',
      'An active subscription is required to use this feature',
      403,
    );
  }

  async resolve(
    who: Who,
    mode: DriveMode,
  ): Promise<{
    scope: DriveScope;
    isOwner: boolean;
    readOnlyUntil: Date | null;
  }> {
    const owner = await this.owner(who.businessId);
    const plan = await this.plan(owner);
    this.assertPlanAllows(plan, mode);
    const isOwner = owner === who.accountId;
    if (!isOwner && !(await this.store.hasGrant(who.businessId, who.accountId)))
      throw new AppError(
        'DRIVE_ACCESS_DENIED',
        'Ask the business owner for Drive access',
        403,
      );
    return {
      scope: { accountId: owner, businessId: who.businessId },
      isOwner,
      readOnlyUntil: plan.readOnlyUntil,
    };
  }

  /** For write paths that start from the owner (the WhatsApp upload link). */
  async assertOwnerCanWrite(ownerAccountId: string): Promise<void> {
    this.assertPlanAllows(await this.plan(ownerAccountId), 'write');
  }

  /** What the app shows: never throws for a missing plan or access. */
  async status(who: Who): Promise<{
    licensed: boolean;
    hasAccess: boolean;
    isOwner: boolean;
    readOnly: boolean;
    readOnlyUntil: Date | null;
  }> {
    const owner = await this.owner(who.businessId);
    const isOwner = owner === who.accountId;
    const plan = await this.plan(owner);
    const hasAccess =
      isOwner || (await this.store.hasGrant(who.businessId, who.accountId));
    return {
      licensed: plan.licensed,
      hasAccess,
      isOwner,
      readOnly: plan.readOnlyUntil !== null,
      readOnlyUntil: plan.readOnlyUntil,
    };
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
    this.assertPlanAllows(await this.plan(who.accountId), 'write');
    if (!(await this.store.isActiveMember(who.businessId, memberAccountId)))
      throw new AppError(
        'NOT_FOUND',
        'This person is not in your business',
        404,
      );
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

  async isActiveMember(
    businessId: string,
    accountId: string,
  ): Promise<boolean> {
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
