import type { AdminPermission } from './admin.permissions';

export type AdminPrincipal = {
  id: string;
  email: string;
  name: string;
  roleId: string;
  roleKey: string;
  roleName: string;
  permissions: Set<AdminPermission>;
  mustChangePassword: boolean;
  totpEnabled: boolean;
  /** Epoch seconds of the interactive login behind this session token. */
  authAt: number;
};

/** Who/where an action came from; written into every audit row. */
export type AdminActor = {
  id: string | null;
  email: string | null;
  ip: string | null;
  userAgent: string | null;
};

export type AuditEntry = {
  action: string;
  resourceType?: string;
  resourceId?: string;
  summary: string;
  before?: Record<string, unknown> | null;
  after?: Record<string, unknown> | null;
};

declare module 'fastify' {
  interface FastifyRequest {
    admin?: AdminPrincipal;
  }
}
