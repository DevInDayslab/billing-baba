export type OnboardingState =
  | 'welcome'
  | 'name'
  | 'business'
  | 'type'
  | 'state'
  | 'gst'
  | 'gstin'
  | 'address'
  | 'email'
  | 'confirm'
  | 'edit'
  | 'plan'
  | 'code'
  | 'payment';

export type OnboardingData = {
  name?: string;
  businessName?: string;
  businessType?: string;
  stateName?: string;
  stateCode?: string;
  gstin?: string;
  address?: string;
  email?: string;
  accountId?: string;
  /** True when the account already owns a business (renewal flow). */
  hasBusiness?: boolean;
  planId?: string;
  paymentLinkUrl?: string;
  /** Coupon applied for the chosen plan (sent with the payment link). */
  couponCode?: string;
  /** One line describing the coupon's discount, shown with the payment link. */
  couponSummary?: string;
  /** A friend's referral code was added to the account. */
  referralApplied?: boolean;
  /** After answering one field, return to the summary. */
  editing?: boolean;
  /** Wrong-answer counter for the current question. */
  retries?: number;
};

export type OnboardingSession = {
  phoneE164: string;
  state: OnboardingState;
  data: OnboardingData;
};

export type PlanOption = {
  id: string;
  name: string;
  durationDays: number;
  /** Money string from the database, e.g. "2999.0000". */
  price: string;
};

export interface OnboardingStore {
  get(phoneE164: string): Promise<OnboardingSession | null>;
  save(session: OnboardingSession): Promise<void>;
  delete(phoneE164: string): Promise<void>;
  /** Sessions waiting for a payment to complete. */
  listAwaitingPayment(): Promise<OnboardingSession[]>;
}

export interface OnboardingPorts {
  store: OnboardingStore;
  accounts: {
    findAccountId(phoneE164: string): Promise<string | null>;
    /** Creates the account for this number when missing and stores name/email. */
    ensureAccount(
      phoneE164: string,
      profile: { name: string; email: string },
    ): Promise<string>;
    getProfile(
      accountId: string,
    ): Promise<{ name: string | null; email: string | null } | null>;
    hasBusiness(accountId: string): Promise<boolean>;
    isLicensed(accountId: string): Promise<boolean>;
  };
  businesses: {
    create(
      accountId: string,
      phoneE164: string,
      data: OnboardingData,
    ): Promise<{ id: string; name: string }>;
  };
  plans: { list(): Promise<PlanOption[]> };
  payments: {
    createLink(input: {
      accountId: string;
      planId: string;
      name: string;
      email: string;
      phoneE164: string;
      couponCode?: string;
    }): Promise<{ url: string }>;
  };
  /** Coupon and referral codes typed before paying (same rules as the app). */
  codes: {
    previewCoupon(input: {
      code: string;
      accountId: string;
      planId: string;
    }): Promise<CouponCheck>;
    applyReferral(
      accountId: string,
      code: string,
    ): Promise<{ ok: true } | { ok: false; message: string }>;
  };
  gstin: { validate(value: string): { valid: boolean; error?: string } };
}

export type CouponCheck =
  | {
      valid: true;
      code: string;
      percent: number;
      /** Money strings, e.g. "2999.00". */
      original: string;
      discount: string;
      payable: string;
    }
  /** reason NOT_FOUND means "not a coupon": the code is then tried as a referral code. */
  | { valid: false; reason: string; message: string };

/** How the conversation was entered from the message handler. */
export type OnboardingEntry =
  | { kind: 'new_number' }
  | { kind: 'account_without_business'; accountId: string }
  | { kind: 'unlicensed_owner'; accountId: string };
