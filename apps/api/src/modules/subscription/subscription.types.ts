import type { PurchasablePlan } from './subscription.constants';

export type SubscriptionPlanCode = 'no_plan' | 'gold' | 'platinum' | 'pro';

export type SubscriptionStatusCode =
  | 'active'
  | 'expired'
  | 'pending'
  | 'cancelled';

export type PlanCatalogItem = {
  id: string;
  plan: SubscriptionPlanCode;
  name: string;
  price: string;
  durationDays: number;
  isActive: boolean;
  /** Apple product id for this plan (from APPLE_PRODUCT_PLAN_MAP); null when not sold on Apple. */
  appleProductId?: string | null;
};

export type CurrentSubscriptionResponse = {
  plan: SubscriptionPlanCode;
  planName: string;
  status: SubscriptionStatusCode;
  expiresAt: string | null;
  remainingDays: number | null;
  purchaseDate: string | null;
  renewalDate: string | null;
  licensed: boolean;
};

export type AccountEntitlementsResponse = {
  licensed: boolean;
  plan: SubscriptionPlanCode;
  planName: string;
  status: SubscriptionStatusCode;
  expiresAt: string | null;
  remainingDays: number | null;
  gstCompanyLimit: number;
  gstCompanyCount: number;
  maxGstCompaniesReached: boolean;
  /** Billing provider of the active plan, or null when none. */
  provider: 'razorpay' | 'apple' | null;
  /** Apple only: whether the subscription renews automatically. */
  autoRenews: boolean | null;
  /** Apple only: Sandbox | Production. */
  environment: string | null;
  /** Apple only: active | grace | billing_retry | expired | revoked. */
  providerStatus: string | null;
};

export type SubscriptionHistoryItem = {
  id: string;
  oldPlan: SubscriptionPlanCode;
  newPlan: SubscriptionPlanCode;
  event: string;
  metadata: Record<string, unknown> | null;
  createdAt: string;
};

export type CreateOrderResponse = {
  paymentUuid: string;
  razorpayOrderId: string;
  razorpayKey: string;
  amount: number;
  currency: string;
  businessName: string;
  ownerName: string;
  businessEmail: string;
  businessPhone: string;
  /** Catalogue price and discount in rupees; `amount` (paise) is what is charged. */
  originalAmount: string;
  discountAmount: string;
  couponCode: string | null;
};

export type CreateOrderInput = {
  accountId: string;
  planId: string;
  couponCode?: string;
};

export type VerifyPaymentInput = {
  accountId: string;
  paymentUuid: string;
  razorpayOrderId: string;
  razorpayPaymentId: string;
  razorpaySignature: string;
};

export type VerifyPaymentResponse = {
  activated: boolean;
  plan: SubscriptionPlanCode;
  expiresAt: string;
};

export type PurchasablePlanCode = PurchasablePlan;
