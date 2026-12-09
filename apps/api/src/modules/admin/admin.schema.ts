import { z } from 'zod';

const email = z.string().trim().toLowerCase().email().max(200);
const password = z.string().min(1).max(200);
const uuid = z.string().uuid();
const page = z.coerce.number().int().min(1).default(1);
const limit = z.coerce.number().int().min(1).max(100).default(25);
const reason = z
  .string()
  .trim()
  .min(5, 'Give a short reason (at least 5 characters).')
  .max(500);

export const loginBodySchema = z.object({ email, password });
export const changePasswordBodySchema = z.object({
  currentPassword: password,
  newPassword: password,
});

export const dashboardQuerySchema = z.object({
  range: z.coerce
    .number()
    .refine((v) => v === 7 || v === 30 || v === 90, 'range must be 7, 30 or 90')
    .default(30),
});

export const aiRangeQuerySchema = z.object({
  range: z
    .enum(['7', '30', '90', '180', '365', 'all'])
    .default('30')
    .transform((v) => (v === 'all' ? null : Number(v))),
});

export const accountListQuerySchema = z.object({
  q: z.string().trim().max(100).optional(),
  status: z.enum(['licensed', 'lapsed', 'free']).optional(),
  page,
  limit,
});
export const idParamsSchema = z.object({ id: uuid });

export const expiringQuerySchema = z.object({
  window: z.enum(['upcoming', 'expired']).default('upcoming'),
  days: z.coerce.number().int().min(1).max(365).default(30),
  q: z.string().trim().max(100).optional(),
  contact: z.enum(['never', 'contacted', 'followup_due']).optional(),
  page,
  limit,
});

export const exportQuerySchema = expiringQuerySchema.omit({
  page: true,
  limit: true,
});

export const logContactBodySchema = z.object({
  channel: z.enum(['call', 'whatsapp', 'sms', 'email', 'visit']),
  outcome: z.enum([
    'no_answer',
    'call_back',
    'interested',
    'renewed',
    'not_interested',
    'wrong_number',
    'other',
  ]),
  note: z.string().trim().max(1000).nullable().optional(),
  couponCode: z.string().trim().max(40).nullable().optional(),
  followUpAt: z.coerce.date().nullable().optional(),
});

export const activateBodySchema = z.object({
  durationDays: z.number().int().min(1).max(3650),
  reason,
});
export const extendBodySchema = z.object({
  days: z.number().int().min(1).max(3650),
  reason,
});
export const revokeBodySchema = z.object({ reason });

const couponCode = z
  .string()
  .trim()
  .min(3)
  .max(30)
  .regex(/^[A-Za-z0-9_-]+$/, 'Use letters, numbers, - and _ only.');
const isoDate = z.coerce.date();
const couponFields = {
  description: z.string().trim().max(200).nullable().optional(),
  discountPercent: z.number().gt(0).lt(100),
  maxDiscountAmount: z.number().positive().max(1_000_000).nullable().optional(),
  isActive: z.boolean().optional(),
  validFrom: isoDate.nullable().optional(),
  validTo: isoDate.nullable().optional(),
  usageLimit: z.number().int().min(1).nullable().optional(),
  perAccountLimit: z.number().int().min(1).nullable().optional(),
  applicablePlanIds: z.array(uuid).max(50).optional(),
};
export const createCouponBodySchema = z.object({
  code: couponCode,
  ...couponFields,
});
export const updateCouponBodySchema = z
  .object({ code: couponCode, ...couponFields })
  .partial();

export const createAdminBodySchema = z.object({
  email,
  name: z.string().trim().min(1).max(100),
  roleId: uuid,
  password,
  phone: z.string().trim().max(20).nullable().optional(),
  note: z.string().trim().max(300).nullable().optional(),
});
export const updateAdminBodySchema = z.object({
  name: z.string().trim().min(1).max(100).optional(),
  roleId: uuid.optional(),
  isActive: z.boolean().optional(),
  phone: z.string().trim().max(20).nullable().optional(),
  note: z.string().trim().max(300).nullable().optional(),
});
export const searchQuerySchema = z.object({
  q: z.string().trim().max(100).optional(),
});
export const resetPasswordBodySchema = z.object({ password });

const permissionList = z.array(z.string().min(1).max(60)).max(50);
export const createRoleBodySchema = z.object({
  name: z.string().trim().min(2).max(60),
  description: z.string().trim().max(200).optional(),
  permissions: permissionList,
});
export const updateRoleBodySchema = z.object({
  name: z.string().trim().min(2).max(60).optional(),
  description: z.string().trim().max(200).optional(),
  permissions: permissionList.optional(),
});

export const auditQuerySchema = z.object({
  adminUserId: uuid.optional(),
  action: z.string().trim().max(60).optional(),
  resourceType: z.string().trim().max(40).optional(),
  q: z.string().trim().max(100).optional(),
  from: z.coerce.date().optional(),
  to: z.coerce.date().optional(),
  page,
  limit,
});

export const referralListQuerySchema = z.object({
  q: z.string().trim().max(100).optional(),
  status: z.enum(['signed_up', 'purchased']).optional(),
  page,
  limit,
});

export const updateReferralSettingsBodySchema = z
  .object({
    enabled: z.boolean(),
    rewardDays: z.number().int().min(1).max(365),
    maxTotalRewardDays: z.number().int().min(1).max(3650).nullable(),
    applyWindowDays: z.number().int().min(1).max(365),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, 'Nothing to update.');

export const adjustReferralRewardBodySchema = z.object({
  days: z.number().int().min(0).max(365),
  reason: z.string().trim().min(5).max(500),
});

export const updateRenewalReminderSettingsBodySchema = z
  .object({
    enabled: z.boolean(),
    daysBefore: z.array(z.number().int().min(0).max(60)).min(1).max(6),
    sendFromHour: z.number().int().min(0).max(22),
  })
  .partial()
  .refine((v) => Object.keys(v).length > 0, 'Nothing to update.');

export const forgotPasswordBodySchema = z.object({ email });
export const resetPasswordWithTokenBodySchema = z.object({
  token: z.string().min(20).max(200),
  password,
});
