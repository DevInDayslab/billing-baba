import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import {
  type AdminPermission,
  ALL_ADMIN_PERMISSIONS,
  isAdminPermission,
  SUPER_ADMIN_ROLE_KEY,
} from './admin.permissions';
import { AdminRepository, type AdminUserWithRole } from './admin.repository';
import { checkPasswordStrength, hashPassword } from './admin.security';
import type { AdminActor, AdminPrincipal } from './admin.types';

export function serializeAdminUser(user: AdminUserWithRole) {
  return {
    id: user.id,
    email: user.email,
    name: user.name,
    role: { id: user.roleId, key: user.roleKey, name: user.roleName },
    phone: user.phone,
    note: user.note,
    isActive: user.isActive,
    totpEnabled: user.totpEnabledAt !== null,
    mustChangePassword: user.mustChangePassword,
    lastLoginAt: user.lastLoginAt?.toISOString() ?? null,
    createdAt: user.createdAt.toISOString(),
  };
}

function slugify(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 40);
}

/** Admins and roles management. Enforces anti-escalation rules beyond route permissions. */
export class AdminUsersService {
  constructor(private readonly db: Database) {}

  private isSuper(principal: AdminPrincipal) {
    return principal.roleKey === SUPER_ADMIN_ROLE_KEY;
  }

  /** A non-super admin can never hand out more than they hold. */
  private assertCanGrant(
    principal: AdminPrincipal,
    role: { key: string; permissions: string[] },
  ) {
    if (this.isSuper(principal)) return;
    if (role.key === SUPER_ADMIN_ROLE_KEY) {
      throw new AppError(
        'FORBIDDEN',
        'Only a super admin can assign the super admin role.',
        403,
      );
    }
    for (const permission of role.permissions) {
      if (!principal.permissions.has(permission as AdminPermission)) {
        throw new AppError(
          'FORBIDDEN',
          'You cannot grant permissions you do not hold.',
          403,
        );
      }
    }
  }

  async listUsers(q?: string) {
    const users = await new AdminRepository(this.db).listUsers(q);
    return users.map(serializeAdminUser);
  }

  async listRoles() {
    const roles = await new AdminRepository(this.db).listRoles();
    return roles.map((role) => ({
      id: role.id,
      key: role.key,
      name: role.name,
      description: role.description,
      isSystem: role.isSystem,
      userCount: role.userCount,
      permissions:
        role.key === SUPER_ADMIN_ROLE_KEY
          ? [...ALL_ADMIN_PERMISSIONS]
          : role.permissions,
    }));
  }

  async createUser(
    principal: AdminPrincipal,
    actor: AdminActor,
    input: {
      email: string;
      name: string;
      roleId: string;
      password: string;
      phone?: string | null;
      note?: string | null;
    },
  ) {
    const issue = checkPasswordStrength(input.password);
    if (issue) throw new AppError('WEAK_PASSWORD', issue, 400);

    return this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const role = await repo.findRoleById(input.roleId);
      if (!role) throw new AppError('NOT_FOUND', 'Role not found', 404);
      this.assertCanGrant(principal, role);

      const email = input.email.trim().toLowerCase();
      if (await repo.findUserByEmail(email)) {
        throw new AppError(
          'ADMIN_EXISTS',
          'An admin with this email already exists.',
          409,
        );
      }
      const created = await repo.insertUser({
        email,
        name: input.name.trim(),
        phone: input.phone?.trim() || null,
        note: input.note?.trim() || null,
        roleId: role.id,
        passwordHash: await hashPassword(input.password),
        mustChangePassword: true,
        createdBy: principal.id,
      });
      if (!created)
        throw new AppError('CREATE_FAILED', 'Could not create admin', 500);
      await repo.insertAudit(actor, {
        action: 'admin_user.create',
        resourceType: 'admin_user',
        resourceId: created.id,
        summary: `Created admin ${email} with role ${role.name}`,
        after: { email, role: role.key },
      });
      const full = await repo.findUserById(created.id);
      return serializeAdminUser(full as AdminUserWithRole);
    });
  }

  async updateUser(
    principal: AdminPrincipal,
    actor: AdminActor,
    id: string,
    input: {
      name?: string;
      roleId?: string;
      isActive?: boolean;
      phone?: string | null;
      note?: string | null;
    },
  ) {
    return this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const target = await repo.findUserById(id);
      if (!target) throw new AppError('NOT_FOUND', 'Admin not found', 404);
      if (target.roleKey === SUPER_ADMIN_ROLE_KEY && !this.isSuper(principal)) {
        throw new AppError(
          'FORBIDDEN',
          'Only a super admin can modify a super admin.',
          403,
        );
      }
      if (target.id === principal.id && input.isActive === false) {
        throw new AppError('FORBIDDEN', 'You cannot deactivate yourself.', 403);
      }

      let newRole = null;
      if (input.roleId && input.roleId !== target.roleId) {
        newRole = await repo.findRoleById(input.roleId);
        if (!newRole) throw new AppError('NOT_FOUND', 'Role not found', 404);
        this.assertCanGrant(principal, newRole);
        if (target.id === principal.id) {
          throw new AppError(
            'FORBIDDEN',
            'You cannot change your own role.',
            403,
          );
        }
      }

      const losingSuper =
        target.roleKey === SUPER_ADMIN_ROLE_KEY &&
        target.isActive &&
        (input.isActive === false ||
          (newRole && newRole.key !== SUPER_ADMIN_ROLE_KEY));
      if (losingSuper && (await repo.countActiveSuperAdmins()) <= 1) {
        throw new AppError(
          'LAST_SUPER_ADMIN',
          'There must be at least one active super admin.',
          409,
        );
      }

      const revokeSessions =
        input.isActive === false || (newRole !== null && newRole !== undefined);
      await repo.updateUser(id, {
        ...(input.name !== undefined ? { name: input.name.trim() } : {}),
        ...(input.phone !== undefined
          ? { phone: input.phone?.trim() || null }
          : {}),
        ...(input.note !== undefined
          ? { note: input.note?.trim() || null }
          : {}),
        ...(newRole ? { roleId: newRole.id } : {}),
        ...(input.isActive !== undefined ? { isActive: input.isActive } : {}),
        ...(revokeSessions ? { tokenVersion: target.tokenVersion + 1 } : {}),
      });
      const fresh = (await repo.findUserById(id)) as AdminUserWithRole;
      await repo.insertAudit(actor, {
        action: 'admin_user.update',
        resourceType: 'admin_user',
        resourceId: id,
        summary: `Updated admin ${target.email}`,
        before: {
          name: target.name,
          role: target.roleKey,
          isActive: target.isActive,
          phone: target.phone,
          note: target.note,
        },
        after: {
          name: fresh.name,
          role: fresh.roleKey,
          isActive: fresh.isActive,
          phone: fresh.phone,
          note: fresh.note,
        },
      });
      return serializeAdminUser(fresh);
    });
  }

  async resetPassword(
    principal: AdminPrincipal,
    actor: AdminActor,
    id: string,
    password: string,
  ) {
    const issue = checkPasswordStrength(password);
    if (issue) throw new AppError('WEAK_PASSWORD', issue, 400);
    await this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const target = await repo.findUserById(id);
      if (!target) throw new AppError('NOT_FOUND', 'Admin not found', 404);
      if (target.roleKey === SUPER_ADMIN_ROLE_KEY && !this.isSuper(principal)) {
        throw new AppError('FORBIDDEN', 'Only a super admin can do this.', 403);
      }
      await repo.updateUser(id, {
        passwordHash: await hashPassword(password),
        mustChangePassword: true,
        failedLoginCount: 0,
        lockedUntil: null,
        tokenVersion: target.tokenVersion + 1,
      });
      await repo.insertAudit(actor, {
        action: 'admin_user.reset_password',
        resourceType: 'admin_user',
        resourceId: id,
        summary: `Reset password for ${target.email}`,
      });
    });
  }

  async resetTwoFactor(
    principal: AdminPrincipal,
    actor: AdminActor,
    id: string,
  ) {
    await this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const target = await repo.findUserById(id);
      if (!target) throw new AppError('NOT_FOUND', 'Admin not found', 404);
      if (target.roleKey === SUPER_ADMIN_ROLE_KEY && !this.isSuper(principal)) {
        throw new AppError('FORBIDDEN', 'Only a super admin can do this.', 403);
      }
      await repo.updateUser(id, {
        totpSecretEnc: null,
        totpEnabledAt: null,
        totpLastStep: null,
        tokenVersion: target.tokenVersion + 1,
      });
      await repo.insertAudit(actor, {
        action: 'admin_user.reset_2fa',
        resourceType: 'admin_user',
        resourceId: id,
        summary: `Reset two-factor for ${target.email}`,
      });
    });
  }

  private validatePermissions(permissions: string[]): string[] {
    const unique = [...new Set(permissions)];
    const bad = unique.filter((p) => !isAdminPermission(p));
    if (bad.length) {
      throw new AppError(
        'VALIDATION_ERROR',
        `Unknown permissions: ${bad.join(', ')}`,
        400,
      );
    }
    return unique;
  }

  async createRole(
    principal: AdminPrincipal,
    actor: AdminActor,
    input: { name: string; description?: string; permissions: string[] },
  ) {
    const permissions = this.validatePermissions(input.permissions);
    const key = slugify(input.name);
    if (!key)
      throw new AppError('VALIDATION_ERROR', 'Role name is invalid.', 400);
    this.assertCanGrant(principal, { key, permissions });
    return this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      if (await repo.findRoleByKey(key)) {
        throw new AppError('ROLE_EXISTS', 'A role with this name exists.', 409);
      }
      const role = await repo.insertRole({
        key,
        name: input.name.trim(),
        description: input.description?.trim() || null,
        permissions,
        isSystem: false,
      });
      await repo.insertAudit(actor, {
        action: 'role.create',
        resourceType: 'admin_role',
        resourceId: role?.id,
        summary: `Created role ${input.name}`,
        after: { permissions },
      });
      return role;
    });
  }

  async updateRole(
    principal: AdminPrincipal,
    actor: AdminActor,
    id: string,
    input: { name?: string; description?: string; permissions?: string[] },
  ) {
    return this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const role = await repo.findRoleById(id);
      if (!role) throw new AppError('NOT_FOUND', 'Role not found', 404);
      if (role.isSystem) {
        throw new AppError(
          'ROLE_LOCKED',
          'Built-in roles cannot be edited. Create a custom role instead.',
          409,
        );
      }
      const permissions = input.permissions
        ? this.validatePermissions(input.permissions)
        : role.permissions;
      this.assertCanGrant(principal, { key: role.key, permissions });
      const updated = await repo.updateRole(id, {
        ...(input.name ? { name: input.name.trim() } : {}),
        ...(input.description !== undefined
          ? { description: input.description.trim() || null }
          : {}),
        permissions,
      });
      // Role changes should bite immediately for everyone holding the role.
      await repo.bumpTokenVersionForRole(id);
      await repo.insertAudit(actor, {
        action: 'role.update',
        resourceType: 'admin_role',
        resourceId: id,
        summary: `Updated role ${role.name}`,
        before: { name: role.name, permissions: role.permissions },
        after: { name: updated?.name, permissions },
      });
      return updated;
    });
  }

  /** Signs the person out of every device immediately (token version bump). */
  async revokeSessions(
    principal: AdminPrincipal,
    actor: AdminActor,
    id: string,
  ) {
    await this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const target = await repo.findUserById(id);
      if (!target) throw new AppError('NOT_FOUND', 'Admin not found', 404);
      if (target.roleKey === SUPER_ADMIN_ROLE_KEY && !this.isSuper(principal)) {
        throw new AppError('FORBIDDEN', 'Only a super admin can do this.', 403);
      }
      await repo.updateUser(id, { tokenVersion: target.tokenVersion + 1 });
      await repo.insertAudit(actor, {
        action: 'admin_user.revoke_sessions',
        resourceType: 'admin_user',
        resourceId: id,
        summary: `Signed ${target.email} out of all devices`,
      });
    });
  }

  async deleteRole(principal: AdminPrincipal, actor: AdminActor, id: string) {
    await this.db.transaction(async (tx) => {
      const repo = new AdminRepository(tx as unknown as Database);
      const role = await repo.findRoleById(id);
      if (!role) throw new AppError('NOT_FOUND', 'Role not found', 404);
      if (role.isSystem) {
        throw new AppError(
          'ROLE_LOCKED',
          'Built-in roles cannot be deleted.',
          409,
        );
      }
      this.assertCanGrant(principal, role);
      if ((await repo.countUsersWithRole(id)) > 0) {
        throw new AppError(
          'ROLE_IN_USE',
          'Move everyone off this role before deleting it.',
          409,
        );
      }
      await repo.deleteRole(id);
      await repo.insertAudit(actor, {
        action: 'role.delete',
        resourceType: 'admin_role',
        resourceId: id,
        summary: `Deleted role ${role.name}`,
        before: { name: role.name, permissions: role.permissions },
      });
    });
  }
}
