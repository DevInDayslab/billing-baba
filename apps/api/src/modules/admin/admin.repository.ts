import { and, asc, desc, eq, gte, ilike, lte, or, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { adminAuditLogs, adminRoles, adminUsers } from '../../db/schema';
import type { AdminActor, AuditEntry } from './admin.types';

export type AdminUserWithRole = typeof adminUsers.$inferSelect & {
  roleKey: string;
  roleName: string;
  rolePermissions: string[];
};

const userWithRole = {
  user: adminUsers,
  roleKey: adminRoles.key,
  roleName: adminRoles.name,
  rolePermissions: adminRoles.permissions,
};

function flatten(row: {
  user: typeof adminUsers.$inferSelect;
  roleKey: string;
  roleName: string;
  rolePermissions: string[];
}): AdminUserWithRole {
  return { ...row.user, ...pickRole(row) };
}
function pickRole(row: {
  roleKey: string;
  roleName: string;
  rolePermissions: string[];
}) {
  return {
    roleKey: row.roleKey,
    roleName: row.roleName,
    rolePermissions: row.rolePermissions,
  };
}

export class AdminRepository {
  constructor(private readonly db: Database) {}

  async findUserByEmail(email: string) {
    const [row] = await this.db
      .select(userWithRole)
      .from(adminUsers)
      .innerJoin(adminRoles, eq(adminRoles.id, adminUsers.roleId))
      .where(eq(adminUsers.email, email.trim().toLowerCase()))
      .limit(1);
    return row ? flatten(row) : null;
  }

  async findUserById(id: string) {
    const [row] = await this.db
      .select(userWithRole)
      .from(adminUsers)
      .innerJoin(adminRoles, eq(adminRoles.id, adminUsers.roleId))
      .where(eq(adminUsers.id, id))
      .limit(1);
    return row ? flatten(row) : null;
  }

  async listUsers(q?: string) {
    const like = q ? `%${q.replace(/[%_]/g, '\\$&')}%` : null;
    const rows = await this.db
      .select(userWithRole)
      .from(adminUsers)
      .innerJoin(adminRoles, eq(adminRoles.id, adminUsers.roleId))
      .where(
        like
          ? or(
              ilike(adminUsers.name, like),
              ilike(adminUsers.email, like),
              ilike(adminUsers.phone, like),
              ilike(adminUsers.note, like),
              ilike(adminRoles.name, like),
            )
          : undefined,
      )
      .orderBy(asc(adminUsers.createdAt));
    return rows.map(flatten);
  }

  async countActiveSuperAdmins(): Promise<number> {
    const [row] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(adminUsers)
      .innerJoin(adminRoles, eq(adminRoles.id, adminUsers.roleId))
      .where(
        and(eq(adminRoles.key, 'super_admin'), eq(adminUsers.isActive, true)),
      );
    return row?.count ?? 0;
  }

  async insertUser(values: typeof adminUsers.$inferInsert) {
    const [row] = await this.db.insert(adminUsers).values(values).returning();
    return row;
  }

  async updateUser(
    id: string,
    values: Partial<typeof adminUsers.$inferInsert>,
  ) {
    const [row] = await this.db
      .update(adminUsers)
      .set({ ...values, updatedAt: new Date() })
      .where(eq(adminUsers.id, id))
      .returning();
    return row ?? null;
  }

  async bumpTokenVersionForRole(roleId: string) {
    await this.db
      .update(adminUsers)
      .set({ tokenVersion: sql`${adminUsers.tokenVersion} + 1` })
      .where(eq(adminUsers.roleId, roleId));
  }

  async registerFailedLogin(id: string, lockAfter: number, lockMs: number) {
    const [row] = await this.db
      .update(adminUsers)
      .set({
        failedLoginCount: sql`${adminUsers.failedLoginCount} + 1`,
        lockedUntil: sql`case when ${adminUsers.failedLoginCount} + 1 >= ${lockAfter}
          then now() + (${lockMs} * interval '1 millisecond') else ${adminUsers.lockedUntil} end`,
        updatedAt: new Date(),
      })
      .where(eq(adminUsers.id, id))
      .returning({
        failedLoginCount: adminUsers.failedLoginCount,
        lockedUntil: adminUsers.lockedUntil,
      });
    return row ?? null;
  }

  async listRoles() {
    const roles = await this.db
      .select()
      .from(adminRoles)
      .orderBy(desc(adminRoles.isSystem), asc(adminRoles.name));
    const counts = await this.db
      .select({
        roleId: adminUsers.roleId,
        count: sql<number>`count(*)::int`,
      })
      .from(adminUsers)
      .groupBy(adminUsers.roleId);
    const byRole = new Map(counts.map((c) => [c.roleId, c.count]));
    return roles.map((role) => ({
      ...role,
      userCount: byRole.get(role.id) ?? 0,
    }));
  }

  async findRoleById(id: string) {
    const [row] = await this.db
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.id, id))
      .limit(1);
    return row ?? null;
  }

  async findRoleByKey(key: string) {
    const [row] = await this.db
      .select()
      .from(adminRoles)
      .where(eq(adminRoles.key, key))
      .limit(1);
    return row ?? null;
  }

  async countUsersWithRole(roleId: string): Promise<number> {
    const [row] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(adminUsers)
      .where(eq(adminUsers.roleId, roleId));
    return row?.count ?? 0;
  }

  async deleteRole(id: string) {
    await this.db.delete(adminRoles).where(eq(adminRoles.id, id));
  }

  async insertRole(values: typeof adminRoles.$inferInsert) {
    const [row] = await this.db.insert(adminRoles).values(values).returning();
    return row;
  }

  async updateRole(
    id: string,
    values: Partial<typeof adminRoles.$inferInsert>,
  ) {
    const [row] = await this.db
      .update(adminRoles)
      .set({ ...values, updatedAt: new Date() })
      .where(eq(adminRoles.id, id))
      .returning();
    return row ?? null;
  }

  async insertAudit(actor: AdminActor, entry: AuditEntry) {
    await this.db.insert(adminAuditLogs).values({
      adminUserId: actor.id,
      adminEmail: actor.email,
      action: entry.action,
      resourceType: entry.resourceType ?? null,
      resourceId: entry.resourceId ?? null,
      summary: entry.summary,
      before: entry.before ?? null,
      after: entry.after ?? null,
      ip: actor.ip,
      userAgent: actor.userAgent?.slice(0, 300) ?? null,
    });
  }

  async listAudit(filter: {
    adminUserId?: string;
    action?: string;
    resourceType?: string;
    q?: string;
    from?: Date;
    to?: Date;
    limit: number;
    offset: number;
  }) {
    const conditions = [
      filter.adminUserId
        ? eq(adminAuditLogs.adminUserId, filter.adminUserId)
        : undefined,
      filter.action
        ? ilike(adminAuditLogs.action, `${filter.action}%`)
        : undefined,
      filter.resourceType
        ? eq(adminAuditLogs.resourceType, filter.resourceType)
        : undefined,
      filter.q
        ? or(
            ilike(adminAuditLogs.summary, `%${filter.q}%`),
            ilike(adminAuditLogs.adminEmail, `%${filter.q}%`),
            ilike(adminAuditLogs.resourceId, `%${filter.q}%`),
          )
        : undefined,
      filter.from ? gte(adminAuditLogs.createdAt, filter.from) : undefined,
      filter.to ? lte(adminAuditLogs.createdAt, filter.to) : undefined,
    ].filter((c) => c !== undefined);
    const where = conditions.length ? and(...conditions) : undefined;
    const rows = await this.db
      .select()
      .from(adminAuditLogs)
      .where(where)
      .orderBy(desc(adminAuditLogs.createdAt))
      .limit(filter.limit)
      .offset(filter.offset);
    const [total] = await this.db
      .select({ count: sql<number>`count(*)::int` })
      .from(adminAuditLogs)
      .where(where);
    return { rows, total: total?.count ?? 0 };
  }
}
