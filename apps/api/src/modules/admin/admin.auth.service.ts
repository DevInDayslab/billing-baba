import type { AdminConfig } from '../../config/app_config';
import type { Database } from '../../db/client';
import { AppError } from '../../shared/errors/app-error';
import { resolvePermissions } from './admin.permissions';
import { AdminRepository, type AdminUserWithRole } from './admin.repository';
import {
  type AdminTokenPayload,
  checkPasswordStrength,
  dummyPasswordHash,
  hashPassword,
  signAdminToken,
  verifyPassword,
} from './admin.security';
import type { AdminActor, AdminPrincipal } from './admin.types';

export const SESSION_TTL_SECONDS = 30 * 60;
/** A session can be refreshed only until this long after the interactive login. */
export const SESSION_MAX_AGE_SECONDS = 8 * 60 * 60;
const MAX_FAILED_ATTEMPTS = 5;
const LOCK_MS = 15 * 60 * 1000;

const INVALID_CREDENTIALS = () =>
  new AppError('INVALID_CREDENTIALS', 'Invalid email or password.', 401);

export type SessionResult = {
  status: 'authenticated';
  token: string;
  expiresAt: string;
  admin: PublicAdmin;
};

export type LoginResult = SessionResult;

export type PublicAdmin = {
  id: string;
  email: string;
  name: string;
  role: { id: string; key: string; name: string };
  permissions: string[];
  mustChangePassword: boolean;
};

export function toPrincipal(
  user: AdminUserWithRole,
  authAt: number,
): AdminPrincipal {
  return {
    id: user.id,
    email: user.email,
    name: user.name,
    roleId: user.roleId,
    roleKey: user.roleKey,
    roleName: user.roleName,
    permissions: resolvePermissions(user.roleKey, user.rolePermissions),
    mustChangePassword: user.mustChangePassword,
    authAt,
  };
}

export function toPublicAdmin(principal: AdminPrincipal): PublicAdmin {
  return {
    id: principal.id,
    email: principal.email,
    name: principal.name,
    role: {
      id: principal.roleId,
      key: principal.roleKey,
      name: principal.roleName,
    },
    permissions: [...principal.permissions].sort(),
    mustChangePassword: principal.mustChangePassword,
  };
}

export class AdminAuthService {
  private readonly repo: AdminRepository;

  constructor(
    db: Database,
    private readonly config: AdminConfig,
  ) {
    this.repo = new AdminRepository(db);
  }

  private issueSession(user: AdminUserWithRole, authAt: number): SessionResult {
    const token = signAdminToken(this.config.jwtSecret, {
      sub: user.id,
      purpose: 'session',
      tv: user.tokenVersion,
      auth: authAt,
      ttlSeconds: SESSION_TTL_SECONDS,
    });
    return {
      status: 'authenticated',
      token,
      expiresAt: new Date(
        Date.now() + SESSION_TTL_SECONDS * 1000,
      ).toISOString(),
      admin: toPublicAdmin(toPrincipal(user, authAt)),
    };
  }

  private nowSeconds() {
    return Math.floor(Date.now() / 1000);
  }

  private assertUsable(user: AdminUserWithRole | null): asserts user {
    if (!user || !user.isActive) throw INVALID_CREDENTIALS();
    if (user.lockedUntil && user.lockedUntil > new Date()) {
      throw new AppError(
        'ACCOUNT_LOCKED',
        'Too many failed attempts. Try again in a few minutes.',
        423,
      );
    }
  }

  private async fail(
    user: AdminUserWithRole,
    actor: AdminActor,
    reason: string,
  ): Promise<never> {
    const result = await this.repo.registerFailedLogin(
      user.id,
      MAX_FAILED_ATTEMPTS,
      LOCK_MS,
    );
    await this.repo.insertAudit(
      { ...actor, id: user.id, email: user.email },
      {
        action: 'auth.login_failed',
        resourceType: 'admin_user',
        resourceId: user.id,
        summary: `Failed sign-in (${reason})`,
        after: { failedLoginCount: result?.failedLoginCount ?? null },
      },
    );
    throw INVALID_CREDENTIALS();
  }

  private async succeed(
    user: AdminUserWithRole,
    actor: AdminActor,
    authAt: number,
  ): Promise<SessionResult> {
    await this.repo.updateUser(user.id, {
      failedLoginCount: 0,
      lockedUntil: null,
      lastLoginAt: new Date(),
    });
    await this.repo.insertAudit(
      { ...actor, id: user.id, email: user.email },
      {
        action: 'auth.login',
        resourceType: 'admin_user',
        resourceId: user.id,
        summary: 'Signed in',
      },
    );
    return this.issueSession(user, authAt);
  }

  async login(
    email: string,
    password: string,
    actor: AdminActor,
  ): Promise<LoginResult> {
    const user = await this.repo.findUserByEmail(email);
    if (!user) {
      await verifyPassword(password, await dummyPasswordHash());
      throw INVALID_CREDENTIALS();
    }
    const passwordOk = await verifyPassword(password, user.passwordHash);
    this.assertUsable(user);
    if (!passwordOk) await this.fail(user, actor, 'bad password');

    return this.succeed(user, actor, this.nowSeconds());
  }

  private async loadForToken(payload: AdminTokenPayload) {
    const user = await this.repo.findUserById(payload.sub);
    if (!user || !user.isActive || user.tokenVersion !== payload.tv) {
      throw new AppError('UNAUTHORIZED', 'Session is no longer valid.', 401);
    }
    return user;
  }

  async refresh(payload: AdminTokenPayload): Promise<SessionResult> {
    if (this.nowSeconds() - payload.auth > SESSION_MAX_AGE_SECONDS) {
      throw new AppError('SESSION_EXPIRED', 'Please sign in again.', 401);
    }
    const user = await this.loadForToken(payload);
    return this.issueSession(user, payload.auth);
  }

  async changePassword(
    principal: AdminPrincipal,
    currentPassword: string,
    newPassword: string,
    actor: AdminActor,
  ): Promise<SessionResult> {
    const user = await this.repo.findUserById(principal.id);
    if (!user) throw new AppError('UNAUTHORIZED', 'Session invalid.', 401);
    if (!(await verifyPassword(currentPassword, user.passwordHash))) {
      throw new AppError(
        'INVALID_CREDENTIALS',
        'Current password is incorrect.',
        400,
      );
    }
    const issue = checkPasswordStrength(newPassword);
    if (issue) throw new AppError('WEAK_PASSWORD', issue, 400);
    if (await verifyPassword(newPassword, user.passwordHash)) {
      throw new AppError(
        'WEAK_PASSWORD',
        'New password must differ from the current one.',
        400,
      );
    }
    await this.repo.updateUser(user.id, {
      passwordHash: await hashPassword(newPassword),
      mustChangePassword: false,
      tokenVersion: user.tokenVersion + 1,
    });
    const fresh = await this.repo.findUserById(user.id);
    if (!fresh) throw new AppError('UNAUTHORIZED', 'Session invalid.', 401);
    await this.repo.insertAudit(actor, {
      action: 'auth.password_changed',
      resourceType: 'admin_user',
      resourceId: user.id,
      summary: 'Changed own password',
    });
    return this.issueSession(fresh, principal.authAt);
  }
}
