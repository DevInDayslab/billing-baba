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
  'outreach.view': 'View renewal outreach history',
  'outreach.log': 'Log customer contacts and follow-ups',
  'outreach.export': 'Export renewal lists as CSV',
  'outreach.send': 'Send WhatsApp renewal reminders and set automatic ones',
  'referrals.view': 'View referrals and rewards',
  'referrals.manage': 'Change referral settings and adjust rewards',
  'ai.view': 'View AI usage and estimated cost',
  'audit.view': 'View the audit log',
} as const;

export type AdminPermission = keyof typeof ADMIN_PERMISSIONS;

export type AdminPermissionMeta = {
  group: string;
  label: string;
  /** What the holder can do. */
  grants: string[];
  /** What it deliberately does not allow. */
  limits: string;
  /** Needs another permission to be useful. */
  requires?: AdminPermission[];
};

/** Plain-language detail shown when creating or editing a role. */
export const ADMIN_PERMISSION_META: Record<
  AdminPermission,
  AdminPermissionMeta
> = {
  'dashboard.view': {
    group: 'Overview',
    label: 'View dashboard',
    grants: [
      'Signups, active accounts, plan distribution, conversion and trend charts',
      'Licences expiring soon (counts)',
    ],
    limits: 'Aggregate numbers only. Revenue figures need "View revenue".',
  },
  'revenue.view': {
    group: 'Overview',
    label: 'View revenue',
    grants: [
      'Revenue totals and daily revenue chart',
      'Coupon discount totals',
    ],
    limits:
      'Read-only. Does not show individual payments (see "View payments").',
    requires: ['dashboard.view'],
  },
  'accounts.view': {
    group: 'Customers',
    label: 'View accounts',
    grants: [
      'Search customer accounts',
      'See name, phone, email, business names, plan, expiry and licence history',
    ],
    limits:
      'No invoices, parties, stock or other business data. Cannot edit customer details. Each account view is logged.',
  },
  'subscriptions.view': {
    group: 'Customers',
    label: 'View subscriptions',
    grants: ["See an account's subscriptions and renewal state"],
    limits: 'Read-only.',
    requires: ['accounts.view'],
  },
  'payments.view': {
    group: 'Customers',
    label: 'View payments',
    grants: ['See each payment, amount, status, provider and coupon used'],
    limits: 'Cannot refund, charge or change payments.',
    requires: ['accounts.view'],
  },
  'licences.view': {
    group: 'Licences',
    label: 'View licences',
    grants: [
      'Licence expiry list (upcoming and recently expired)',
      'Licence history on an account',
    ],
    limits: 'Read-only. Changing a licence needs the actions below.',
  },
  'licences.activate': {
    group: 'Licences',
    label: 'Activate licences',
    grants: [
      'Give an unlicensed account a licence for a chosen number of days, without payment',
    ],
    limits:
      'Only for accounts with no active licence. A reason is required and logged.',
    requires: ['accounts.view'],
  },
  'licences.extend': {
    group: 'Licences',
    label: 'Extend licences',
    grants: ['Add days to an active licence (goodwill, compensation)'],
    limits:
      'Cannot shorten or cancel. Not available for licences billed through Apple. Reason required and logged.',
    requires: ['accounts.view'],
  },
  'licences.revoke': {
    group: 'Licences',
    label: 'Revoke licences',
    grants: ['End an active licence immediately'],
    limits:
      'No refund is issued. Not available for Apple-billed licences. Reason required and logged. Give this sparingly.',
    requires: ['accounts.view'],
  },
  'coupons.view': {
    group: 'Coupons',
    label: 'View coupons',
    grants: [
      'See all coupons with checkouts started, paid, discount given and revenue',
      'See who used a coupon',
    ],
    limits: 'Read-only.',
  },
  'coupons.manage': {
    group: 'Coupons',
    label: 'Manage coupons',
    grants: [
      'Create coupons',
      'Change percentage, dates, limits and plans',
      'Activate or deactivate',
    ],
    limits:
      'Percentage coupons only. A code cannot change once customers have used it. Every change is logged.',
    requires: ['coupons.view'],
  },
  'admins.view': {
    group: 'Team',
    label: 'View admin users and roles',
    grants: [
      'See who has admin access, their role, last sign-in and role definitions',
    ],
    limits: 'Read-only.',
  },
  'admins.manage': {
    group: 'Team',
    label: 'Manage admin users',
    grants: [
      'Add admins',
      'Change role, disable access',
      "Reset someone's password",
    ],
    limits:
      'Cannot grant permissions you do not have, cannot touch a super admin, cannot change your own role.',
    requires: ['admins.view'],
  },
  'roles.manage': {
    group: 'Team',
    label: 'Manage roles',
    grants: ['Create custom roles and edit their permissions'],
    limits:
      'Built-in roles are locked. You can only grant permissions you hold yourself.',
    requires: ['admins.view'],
  },
  'outreach.view': {
    group: 'Renewals & outreach',
    label: 'View outreach history',
    grants: [
      'See who contacted a customer, when, how and the outcome',
      'See follow-ups on the licence expiry list',
    ],
    limits: 'Read-only.',
    requires: ['licences.view'],
  },
  'outreach.log': {
    group: 'Renewals & outreach',
    label: 'Log contacts',
    grants: [
      'Record a call, WhatsApp or email to a customer with outcome and note',
      'Set a follow-up date and note which coupon was offered',
      'Copy a ready-made renewal message',
    ],
    limits:
      "Cannot edit or delete past entries. Entries carry the staff member's name.",
    requires: ['outreach.view'],
  },
  'outreach.export': {
    group: 'Renewals & outreach',
    label: 'Export CSV',
    grants: [
      'Download the filtered licence-expiry list with contact status as a CSV file',
    ],
    limits:
      'Contains customer phone numbers and emails. Every export is recorded in the audit log.',
    requires: ['outreach.view'],
  },
  'outreach.send': {
    group: 'Renewals & outreach',
    label: 'Send renewal reminders',
    grants: [
      'Send the approved WhatsApp renewal reminder to a customer whose plan is expiring or expired',
      'Turn automatic renewal reminders on or off and choose when they are sent',
    ],
    limits:
      'Only the fixed, approved template can be sent. Each send is logged as a contact and in the audit log.',
    requires: ['outreach.view'],
  },
  'referrals.view': {
    group: 'Referrals',
    label: 'View referrals',
    grants: [
      'See who referred whom, purchase status and reward days',
      'See referral programme totals and settings',
    ],
    limits: 'Read-only.',
  },
  'referrals.manage': {
    group: 'Referrals',
    label: 'Manage referrals',
    grants: [
      'Turn the referral programme on or off',
      'Change reward days, the reward cap and the window for entering a code',
      "Grant, change or cancel a single referral's reward",
    ],
    limits:
      'Settings apply to future rewards only. Rewards already added to a licence are changed through the licence actions. Every change is recorded in the audit log.',
    requires: ['referrals.view'],
  },
  'ai.view': {
    group: 'Overview',
    label: 'View AI usage and cost',
    grants: [
      'Total and per-customer Billing Baba AI usage (messages, tokens) over a period',
      'Estimated AI cost in rupees and how it compares with what the customer pays',
    ],
    limits:
      'Estimates from token counts and configured list prices, not a bill. Never shows what customers asked the AI.',
  },
  'audit.view': {
    group: 'System',
    label: 'View audit log',
    grants: ['See every admin action with who, what, before/after and when'],
    limits: 'Read-only. The log cannot be edited or deleted.',
  },
};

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
