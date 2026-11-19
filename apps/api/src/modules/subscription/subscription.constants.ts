export const PURCHASABLE_PLANS = ['pro'] as const;

export type PurchasablePlan = (typeof PURCHASABLE_PLANS)[number];

export const GST_COMPANY_LIMIT = 2;

/** Owned companies an unlicensed account may create (preview onboarding). */
export const UNLICENSED_OWNED_COMPANY_LIMIT = 1;

export const SUBSCRIPTION_HISTORY_EVENTS = {
  PURCHASED: 'PURCHASED',
  UPGRADED: 'UPGRADED',
  RENEWED: 'RENEWED',
  EXPIRED: 'EXPIRED',
  DOWNGRADED: 'DOWNGRADED',
  CANCELLED: 'CANCELLED',
} as const;

export const RAZORPAY_WEBHOOK_EVENTS = {
  PAYMENT_CAPTURED: 'payment.captured',
  ORDER_PAID: 'order.paid',
} as const;

export const PLAN_DISPLAY_NAMES: Record<string, string> = {
  no_plan: 'No Plan',
  gold: 'Gold',
  platinum: 'Platinum',
  pro: 'Billing Baba Pro',
};
