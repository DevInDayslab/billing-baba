/**
 * Permission catalogue for the admin panel. The API checks these on every
 * route; the web UI only mirrors them to hide controls.
 */
export const ADMIN_PERMISSIONS = {
  'dashboard.view': 'View dashboard statistics',
  'revenue.view': 'View revenue figures',
  'accounts.view': 'View customer accounts and licence info',
  'subscriptions.view': 'View subscriptions and renewal lists',
  'payments.view': 'View payment records',
  'licences.view': 'View licence details and expiring list',
  'licences.activate': 'Activate a licence for an account',
  'licences.extend': 'Extend an account licence',
  'licences.revoke': 'Revoke an account licence',
  'coupons.view': 'View coupons and usage reports',
  'coupons.manage': 'Create, edit and deactivate coupons',
  'admins.view': 'View admin users',
  'admins.manage': 'Create and manage admin users',
  'roles.manage': 'Create and edit roles and permissions',
  'audit.view': 'View the audit log',
} as const;

export type AdminPermission = keyof typeof ADMIN_PERMISSIONS;

export const ALL_ADMIN_PERMISSIONS = Object.keys(
  ADMIN_PERMISSIONS,
) as AdminPermission[];

export const SUPER_ADMIN_ROLE_KEY = 'super_admin';

export function isAdminPermission(value: string): value is AdminPermission {
  return Object.hasOwn(ADMIN_PERMISSIONS, value);
}

/** Super admin always holds every permission, regardless of stored list. */
export function resolvePermissions(
  roleKey: string,
  stored: string[],
): Set<AdminPermission> {
  if (roleKey === SUPER_ADMIN_ROLE_KEY) {
    return new Set(ALL_ADMIN_PERMISSIONS);
  }
  return new Set(stored.filter(isAdminPermission));
}
