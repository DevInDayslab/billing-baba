export type Paginated<T> = {
  data: T[];
  meta: { page: number; limit: number; total: number; totalPages: number };
};

export type Admin = {
  id: string;
  email: string;
  name: string;
  role: { id: string; key: string; name: string };
  permissions: string[];
  mustChangePassword: boolean;
};

export type DashboardData = {
  rangeDays: number;
  totals: {
    accounts: number;
    businesses: number;
    licensedAccounts: number;
    activeAccounts30d: number;
  };
  signups: { current: number; previous: number };
  conversion: {
    everPaidAccounts: number;
    overallRate: number;
    rangeSignups: number;
    rangeSignupsPaid: number;
    rangeRate: number;
  };
  planDistribution: { label: string; count: number }[];
  expiring: { in7Days: number; in30Days: number };
  signupSeries: { date: string; count: number }[];
  revenue: null | {
    total: number;
    current: number;
    previous: number;
    couponDiscountGiven: number;
    series: { date: string; amount: number }[];
  };
};

export type AccountRow = {
  id: string;
  name: string | null;
  phone: string;
  email: string | null;
  createdAt: string | null;
  plan: string;
  planExpiresAt: string | null;
  licensed: boolean;
  businesses: number;
  ai: { turns: number; costInr: number } | null;
};

export type AccountDetail = {
  id: string;
  name: string | null;
  phone: string;
  email: string | null;
  createdAt: string | null;
  plan: string;
  planStatus: string;
  planExpiresAt: string | null;
  licensed: boolean;
  language: string;
  timezone: string;
  usage: UsageStats | null;
  activity: {
    lastActiveAt: string | null;
    liveSessions: number;
    devices: { name: string; platform: string; appVersion: string; lastSyncAt: string | null }[];
  };
  revenue: {
    paidPayments: number;
    totalPaid: number;
    couponSavings: number;
    firstPaidAt: string | null;
    lastPaidAt: string | null;
  };
  businesses: {
    id: string;
    name: string;
    createdAt: string | null;
    deleted: boolean;
    type: string | null;
    category: string | null;
    stateCode: string;
    gstRegistered: boolean;
    teamSize: number;
    invoices: number;
  }[];
  subscriptions: {
    id: string;
    plan: string;
    status: string;
    provider: string;
    startsAt: string | null;
    expiresAt: string | null;
    createdAt: string | null;
  }[];
  payments: {
    id: string;
    amount: string;
    originalAmount: string | null;
    discountAmount: string | null;
    couponCode: string | null;
    status: string;
    provider: string;
    paidAt: string | null;
    createdAt: string | null;
  }[];
  history: {
    id: string;
    event: string;
    oldPlan: string;
    newPlan: string;
    metadata: Record<string, unknown> | null;
    createdAt: string | null;
  }[];
};

export type UsageStats = {
  last30Days: number;
  last12Months: number;
  thisLicencePeriod: number;
  lifetime: number;
  lastInvoiceAt: string | null;
};

export type ExpiringRow = {
  id: string;
  name: string | null;
  phone: string;
  email: string | null;
  plan: string;
  planExpiresAt: string | null;
  daysLeft: number;
  provider: string | null;
  /** Outreach fields are present only when the admin holds outreach.view. */
  usage?: UsageStats | null;
  contactCount?: number;
  lastContactAt?: string | null;
  lastOutcome?: string | null;
  lastChannel?: string | null;
  lastContactBy?: string | null;
  lastNote?: string | null;
  lastCoupon?: string | null;
  followUpAt?: string | null;
  followUpDue?: boolean;
};

export type ContactEntry = {
  id: string;
  adminUserId: string | null;
  adminName: string | null;
  channel: string;
  outcome: string;
  note: string | null;
  couponCode: string | null;
  followUpAt: string | null;
  createdAt: string;
};

export type ContactHistory = {
  contacts: ContactEntry[];
};

export type OfferCoupon = {
  code: string;
  discountPercent: number;
  maxDiscountAmount: number | null;
  validTo: string | null;
};

export type CouponStats = {
  checkoutsStarted: number;
  checkoutsPaid: number;
  discountGiven: number;
  revenue: number;
};

export type Coupon = {
  id: string;
  code: string;
  description: string | null;
  discountPercent: number;
  maxDiscountAmount: number | null;
  isActive: boolean;
  status: "active" | "inactive" | "scheduled" | "expired";
  validFrom: string | null;
  validTo: string | null;
  usageLimit: number | null;
  perAccountLimit: number | null;
  applicablePlanIds: string[];
  createdAt: string;
  updatedAt: string;
};

export type CouponListItem = Coupon & { stats: CouponStats };

export type CouponDetail = Coupon & {
  stats: CouponStats;
  purchases: {
    id: string;
    accountId: string | null;
    accountName: string | null;
    accountPhone: string | null;
    originalAmount: number;
    discountAmount: number;
    finalAmount: number;
    redeemedAt: string;
  }[];
};

export type AdminUser = {
  id: string;
  email: string;
  name: string;
  role: { id: string; key: string; name: string };
  phone: string | null;
  note: string | null;
  isActive: boolean;
  mustChangePassword: boolean;
  lastLoginAt: string | null;
  createdAt: string;
};

export type RoleItem = {
  id: string;
  key: string;
  name: string;
  description: string | null;
  isSystem: boolean;
  userCount: number;
  permissions: string[];
};

export type RolesResponse = {
  roles: RoleItem[];
  permissions: PermissionInfo[];
};

export type PermissionInfo = {
  key: string;
  description: string;
  group: string;
  label: string;
  grants: string[];
  limits: string;
  requires?: string[];
};

export type AuditRow = {
  id: string;
  adminUserId: string | null;
  adminEmail: string | null;
  action: string;
  resourceType: string | null;
  resourceId: string | null;
  summary: string;
  before: Record<string, unknown> | null;
  after: Record<string, unknown> | null;
  ip: string | null;
  createdAt: string;
};

export type PlanOption = { id: string; name: string; durationDays: number; price: string };

export type AiPricing = {
  model: string;
  inputUsdPerMTok: number;
  outputUsdPerMTok: number;
  usdInr: number;
  source: "env" | "default" | "unknown-model";
};

export type AiTotals = {
  turns: number;
  llmCalls: number;
  inputTokens: number;
  outputTokens: number;
  costInr: number;
};

export type AiOverview = {
  rangeDays: number | null;
  allTime: boolean;
  bucket: "day" | "week" | "month";
  pricing: AiPricing;
  totals: AiTotals;
  activeUsers: number;
  costPerActiveUserInr: number;
  costPerTurnInr: number;
  lifetime: AiTotals & { users: number };
  series: { date: string; turns: number; costInr: number }[];
  byPlan: { bucket: string; users: number; turns: number; tokens: number; costInr: number }[];
  topUsers: {
    id: string;
    name: string | null;
    phone: string;
    licensed: boolean;
    turns: number;
    tokens: number;
    costInr: number;
    planMonthlyInr: number | null;
    costShareOfPlan: number | null;
  }[];
};

export type AccountAi = {
  pricing: AiPricing;
  last30Days: AiTotals;
  last90Days: AiTotals;
  lifetime: AiTotals;
  lastUsedOn: string | null;
  planMonthlyInr: number | null;
  costShareOfPlan30d: number | null;
  series: { date: string; turns: number; costInr: number }[];
};

export type ReferralSettings = {
  enabled: boolean;
  rewardDays: number;
  maxTotalRewardDays: number | null;
  applyWindowDays: number;
};

export type ReferralOverview = {
  settings: ReferralSettings;
  totals: { referrals: number; purchased: number; referrers: number; daysApplied: number; daysBanked: number };
};

type ReferralParty = { id: string; name: string | null; phone: string | null };

export type ReferralRow = {
  id: string;
  code: string;
  status: "signed_up" | "purchased";
  rewardDays: number;
  rewardState: "none" | "applied" | "banked" | "capped";
  signedUpAt: string | null;
  purchasedAt: string | null;
  rewardedAt: string | null;
  referrer: ReferralParty;
  referee: ReferralParty;
};

export type RenewalReminderSettings = {
  enabled: boolean;
  daysBefore: number[];
  sendFromHour: number;
};
