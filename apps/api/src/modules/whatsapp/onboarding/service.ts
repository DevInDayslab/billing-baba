import {
  BUSINESS_TYPES,
  cleanText,
  formatDuration,
  formatRupees,
  isCancel,
  isSkip,
  matchState,
  parseChoice,
  parseEmail,
  parseYesNo,
  stateFromGstin,
} from './parse';
import type {
  OnboardingData,
  OnboardingEntry,
  OnboardingPorts,
  OnboardingSession,
  OnboardingState,
  PlanOption,
} from './types';

const CANCEL_HINT = 'You can type CANCEL anytime.';

export const MESSAGES = {
  welcome: `Namaste! 🙏 Welcome to Billing Baba.
Billing, stock and accounts, right here on WhatsApp.

What would you like to do?
1. Register my business
2. I already use Billing Baba
3. Learn more

Reply with a number.`,
  existing: `Welcome back! 🙏
If this is the number you registered with, just say hi and I will recognise you.

To use THIS number with your account:
1. Open the Billing Baba app, go to Settings > WhatsApp > Link a number
2. Tap Create code
3. Send me the code here as: LINK 12345678

You can link up to 3 numbers.`,
  learnMore:
    'Billing Baba is billing, inventory, parties, purchases and reports for Indian businesses. It works on Windows, Mac, Android and iPhone, even without internet. See billingbaba.com.\n\nReply 1 to register your business.',
  cancelled: 'Okay, setup cancelled. Message me anytime to start again.',
  askName: `Great! Let's set up your business. It takes about 2 minutes. ${CANCEL_HINT}\n\nWhat is your name?`,
  askBusiness: (name: string) =>
    `Nice to meet you, ${name}! 😊\nWhat is your business name?`,
  askType: `What kind of business do you run?\n${BUSINESS_TYPES.map((t, i) => `${i + 1}. ${t.label}`).join('\n')}\n\nReply with a number.`,
  askState:
    'Which state is your business in? Type the state name, for example: Madhya Pradesh.',
  askGst:
    'Does your business have a GSTIN? 🧾\n1. Yes, I have GSTIN\n2. No GST',
  askGstin: 'Please type your 15-character GSTIN.',
  askAddress:
    'What is your business address? Type it in one message, or reply SKIP to add it later.',
  askEmail:
    'What is your email address? I need it for your payment receipt and licence.',
  askEdit: `What would you like to change?
1. Name
2. Business name
3. Business type
4. State
5. GSTIN
6. Address
7. Email

Reply with a number.`,
  askCode: (plan: string) =>
    `${plan}

Do you have a coupon code or a friend's referral code? 🎟️ Type it here, or reply SKIP to get the payment link.`,
  anotherCode:
    "Any other code? Type it, or reply SKIP to get the payment link.",
  oneCoupon:
    'Only one coupon can be used per purchase. Reply SKIP to get the payment link with your coupon.',
  referralSaved:
    'Referral code saved ✅ Thank you! Your friend is rewarded when your payment is done.',
  noPlans:
    'Plans are not available right now. Please try again in a little while, or see billingbaba.com/pricing.',
  invalid: (what: string) => `Sorry, I did not understand ${what}.`,
} as const;

const EDIT_TARGETS: { label: string; state: OnboardingState }[] = [
  { label: 'Name', state: 'name' },
  { label: 'Business name', state: 'business' },
  { label: 'Business type', state: 'type' },
  { label: 'State', state: 'state' },
  { label: 'GSTIN', state: 'gstin' },
  { label: 'Address', state: 'address' },
  { label: 'Email', state: 'email' },
];

function summary(d: OnboardingData): string {
  const type =
    BUSINESS_TYPES.find((t) => t.id === d.businessType)?.label ??
    d.businessType ??
    '-';
  return [
    'Please check your details:',
    '',
    `Name: ${d.name ?? '-'}`,
    `Business: ${d.businessName ?? '-'}`,
    `Type: ${type}`,
    `State: ${d.stateName ?? '-'}`,
    `GSTIN: ${d.gstin ?? 'Not provided'}`,
    `Address: ${d.address ?? 'Not provided'}`,
    `Email: ${d.email ?? '-'}`,
    '',
    'Reply 1 to confirm, 2 to change something, or CANCEL.',
  ].join('\n');
}

function planLabel(p: PlanOption): string {
  // Catalogue names like "Billing Baba Pro — 3 Months" already say the duration.
  const hasDuration = /\b(day|days|month|months|year|years)\b/i.test(p.name);
  return hasDuration
    ? `${p.name} - ${formatRupees(p.price)}`
    : `${p.name} - ${formatDuration(p.durationDays)} - ${formatRupees(p.price)}`;
}

/** ₹2,999 for whole rupees, ₹2,399.20 otherwise. */
function rupees(value: string): string {
  const n = Number(value);
  if (!Number.isFinite(n)) return value;
  return Number.isInteger(n)
    ? formatRupees(value)
    : `₹${n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

/** Codes are typed loosely on WhatsApp: " save20 " → "SAVE20". */
function normalizeCode(text: string): string | null {
  const code = text.replace(/\s+/g, '').toUpperCase();
  return /^[A-Z0-9_-]{3,40}$/.test(code) ? code : null;
}

function planMenu(plans: PlanOption[]): string {
  const lines = plans.map((p, i) => `${i + 1}. ${planLabel(p)}`);
  return `Choose a plan 🎉\n${lines.join('\n')}\n\nReply with a number. ${CANCEL_HINT}`;
}

/**
 * Text-only conversation that registers a business and sells a plan over WhatsApp.
 * No templates are needed; every step works with typed replies.
 *
 * The business itself is created AFTER payment: the existing app only lets a
 * licensed account add a business with a GSTIN, so the licence comes first.
 */
export class OnboardingService {
  constructor(private readonly ports: OnboardingPorts) {}

  /** Drops any sign-up in progress (e.g. when the number was just linked to an account). */
  async cancel(phoneE164: string): Promise<void> {
    await this.ports.store.delete(phoneE164);
  }

  hasSession(phoneE164: string): Promise<OnboardingSession | null> {
    return this.ports.store.get(phoneE164);
  }

  awaitingPayment(): Promise<OnboardingSession[]> {
    return this.ports.store.listAwaitingPayment();
  }

  isLicensed(accountId: string): Promise<boolean> {
    return this.ports.accounts.isLicensed(accountId);
  }

  /** Starts a conversation for someone the assistant cannot serve yet. */
  async start(phoneE164: string, entry: OnboardingEntry): Promise<string[]> {
    if (entry.kind === 'new_number') {
      await this.save(phoneE164, 'welcome', {});
      return [MESSAGES.welcome];
    }

    const profile = await this.ports.accounts.getProfile(entry.accountId);
    const data: OnboardingData = {
      accountId: entry.accountId,
      name: profile?.name ?? undefined,
      email: profile?.email ?? undefined,
      hasBusiness: entry.kind === 'unlicensed_owner',
    };

    if (entry.kind === 'unlicensed_owner') {
      if (!data.email) {
        await this.save(phoneE164, 'email', data);
        return [
          'Billing Baba AI is available on paid plans. Let me help you choose one right here.',
          MESSAGES.askEmail,
        ];
      }
      return this.enterPlan(phoneE164, data, [
        'Billing Baba AI is available on paid plans. Let me help you choose one right here.',
      ]);
    }

    // Registered account that has no business yet.
    if (!data.name) {
      await this.save(phoneE164, 'name', data);
      return [
        `Welcome back! Let's set up your business. ${CANCEL_HINT}`,
        'What is your name?',
      ];
    }
    await this.save(phoneE164, 'business', data);
    return [
      `Welcome back, ${data.name}! Let's set up your business. ${CANCEL_HINT}`,
      'What is your business name?',
    ];
  }

  /** Handles one message from someone in a conversation. Returns replies, or null if there is none. */
  async handle(phoneE164: string, rawText: string): Promise<string[] | null> {
    const session = await this.ports.store.get(phoneE164);
    if (!session) return null;
    const text = rawText.trim();

    if (isCancel(text)) {
      await this.ports.store.delete(phoneE164);
      return [MESSAGES.cancelled];
    }
    if (!text) return ['Please type your reply. ' + CANCEL_HINT];

    const d = { ...session.data };
    const retry = (what: string) =>
      this.stay(session, { ...d, retries: (d.retries ?? 0) + 1 }, [
        MESSAGES.invalid(what),
      ]);

    switch (session.state) {
      case 'welcome': {
        const choice = parseChoice(text, [
          { label: 'register' },
          { label: 'existing' },
          { label: 'learn more' },
        ]);
        if (!choice) return [MESSAGES.welcome];
        if (choice.label === 'register')
          return this.go(phoneE164, 'name', d, [MESSAGES.askName]);
        // The menu stays usable after these two, so tapping an older button still works.
        if (choice.label === 'existing') return [MESSAGES.existing];
        return [MESSAGES.learnMore];
      }

      case 'name': {
        const name = cleanText(text, 2, 80);
        if (!name) return retry('your name');
        d.name = name;
        return this.afterField(phoneE164, d, 'business', [
          MESSAGES.askBusiness(name.split(' ')[0] ?? name),
        ]);
      }

      case 'business': {
        const businessName = cleanText(text, 2, 120);
        if (!businessName) return retry('the business name');
        d.businessName = businessName;
        return this.afterField(phoneE164, d, 'type', [MESSAGES.askType]);
      }

      case 'type': {
        const type = parseChoice(text, BUSINESS_TYPES);
        if (!type)
          return retry('that business type. Reply with a number from 1 to 7');
        d.businessType = type.id;
        return this.afterField(phoneE164, d, 'state', [MESSAGES.askState]);
      }

      case 'state': {
        const state = matchState(text);
        if (!state) {
          return this.stay(session, { ...d, retries: (d.retries ?? 0) + 1 }, [
            'I could not find that state. Please type the full name, for example Maharashtra or Tamil Nadu.',
          ]);
        }
        d.stateName = state.name;
        d.stateCode = state.code;
        return this.afterField(phoneE164, d, 'gst', [MESSAGES.askGst]);
      }

      case 'gst': {
        const yes = parseYesNo(text);
        if (yes === null) return retry('that. Reply 1 for Yes or 2 for No');
        if (!yes) {
          d.gstin = undefined;
          return this.afterField(phoneE164, d, 'address', [
            MESSAGES.askAddress,
          ]);
        }
        return this.go(phoneE164, 'gstin', d, [MESSAGES.askGstin]);
      }

      case 'gstin': {
        if (d.editing && isSkip(text)) {
          d.gstin = undefined;
          return this.afterField(phoneE164, d, 'address', [
            MESSAGES.askAddress,
          ]);
        }
        const gstin = text.replace(/\s+/g, '').toUpperCase();
        const check = this.ports.gstin.validate(gstin);
        if (!check.valid) {
          return this.stay(session, { ...d, retries: (d.retries ?? 0) + 1 }, [
            `That GSTIN does not look right (${check.error ?? 'invalid'}). Please check and type it again, or reply SKIP if you have none.`,
          ]);
        }
        d.gstin = gstin;
        const fromGstin = stateFromGstin(gstin);
        const notes: string[] = [];
        if (fromGstin && fromGstin.code !== d.stateCode) {
          d.stateName = fromGstin.name;
          d.stateCode = fromGstin.code;
          notes.push(
            `Your GSTIN belongs to ${fromGstin.name}, so I set that as your state.`,
          );
        }
        return this.afterField(phoneE164, d, 'address', [
          ...notes,
          MESSAGES.askAddress,
        ]);
      }

      case 'address': {
        if (isSkip(text)) d.address = undefined;
        else {
          const address = cleanText(text, 5, 300);
          if (!address)
            return retry('that address. Type it in one message, or reply SKIP');
          d.address = address;
        }
        return this.afterField(
          phoneE164,
          d,
          'email',
          [MESSAGES.askEmail],
          d.email,
        );
      }

      case 'email': {
        const email = parseEmail(text);
        if (!email) return retry('that email address');
        d.email = email;
        if (d.hasBusiness) return this.enterPlan(phoneE164, d, []);
        return this.go(phoneE164, 'confirm', { ...d, editing: false }, [
          summary(d),
        ]);
      }

      case 'confirm': {
        const yes = parseYesNo(text);
        if (yes === null)
          return retry('that. Reply 1 to confirm or 2 to change something');
        if (!yes) return this.go(phoneE164, 'edit', d, [MESSAGES.askEdit]);
        if (!d.name || !d.email)
          return this.go(phoneE164, 'name', d, [MESSAGES.askName]);
        const accountId = await this.ports.accounts.ensureAccount(phoneE164, {
          name: d.name,
          email: d.email,
        });
        return this.enterPlan(phoneE164, { ...d, accountId }, [
          'Thank you! ✅ Your details are saved. The last step is choosing a plan. Your business is created as soon as the payment is done.',
        ]);
      }

      case 'edit': {
        const target = parseChoice(text, EDIT_TARGETS);
        if (!target) return retry('that. Reply with a number from 1 to 7');
        const prompts: Partial<Record<OnboardingState, string>> = {
          name: MESSAGES.askName.split('\n\n')[1],
          business: 'What is your business name?',
          type: MESSAGES.askType,
          state: MESSAGES.askState,
          gstin: `${MESSAGES.askGstin} Or reply SKIP to remove it.`,
          address: MESSAGES.askAddress,
          email: MESSAGES.askEmail,
        };
        return this.go(phoneE164, target.state, { ...d, editing: true }, [
          prompts[target.state] ?? '',
        ]);
      }

      case 'plan':
        return this.choosePlan(phoneE164, d, text);

      case 'code':
        return this.handleCode(phoneE164, d, text);

      case 'payment':
        return this.paymentFollowUp(phoneE164, d, text);
    }
  }

  /** Called when payment is confirmed (licence active): creates the business and finishes. */
  async completePaid(session: OnboardingSession): Promise<string[]> {
    const d = session.data;
    const phone = session.phoneE164;
    const replies: string[] = [
      'Payment received! ✅ Your Billing Baba licence is now active.',
    ];

    if (
      d.accountId &&
      !d.hasBusiness &&
      d.businessName &&
      !(await this.ports.accounts.hasBusiness(d.accountId))
    ) {
      try {
        const business = await this.ports.businesses.create(
          d.accountId,
          phone,
          d,
        );
        replies.push(`Your business "${business.name}" is ready. 🎉`);
      } catch (error) {
        const reason = error instanceof Error ? error.message : 'unknown error';
        replies.push(
          `I could not create your business automatically (${reason.slice(0, 120)}). Your payment is safe and your licence is active. Please open the Billing Baba app or message support and we will finish it for you.`,
        );
      }
    }
    replies.push(
      'Download the app at billingbaba.com/download to start billing, or just message me here. Try asking: "what is a delivery challan?"',
    );
    await this.ports.store.delete(phone);
    return replies;
  }

  // ---- internals ----

  private async save(
    phoneE164: string,
    state: OnboardingState,
    data: OnboardingData,
  ) {
    await this.ports.store.save({ phoneE164, state, data });
  }

  private async go(
    phoneE164: string,
    state: OnboardingState,
    data: OnboardingData,
    replies: string[],
  ) {
    await this.save(phoneE164, state, { ...data, retries: 0 });
    return replies.filter(Boolean);
  }

  private async stay(
    session: OnboardingSession,
    data: OnboardingData,
    replies: string[],
  ) {
    await this.save(session.phoneE164, session.state, data);
    return replies;
  }

  /** Moves to the next question, or back to the summary when the person is editing one field. */
  private async afterField(
    phoneE164: string,
    d: OnboardingData,
    next: OnboardingState,
    nextPrompt: string[],
    emailAlreadyKnown?: string,
  ): Promise<string[]> {
    if (d.editing) {
      return this.go(phoneE164, 'confirm', { ...d, editing: false }, [
        summary(d),
      ]);
    }
    if (next === 'email' && emailAlreadyKnown) {
      return this.go(phoneE164, 'confirm', d, [summary(d)]);
    }
    return this.go(phoneE164, next, d, nextPrompt);
  }

  private async enterPlan(
    phoneE164: string,
    d: OnboardingData,
    intro: string[],
  ): Promise<string[]> {
    const plans = await this.ports.plans.list();
    if (plans.length === 0) {
      await this.save(phoneE164, 'plan', d);
      return [...intro, MESSAGES.noPlans];
    }
    await this.save(phoneE164, 'plan', { ...d, retries: 0 });
    return [...intro, planMenu(plans)];
  }

  private async choosePlan(
    phoneE164: string,
    d: OnboardingData,
    text: string,
  ): Promise<string[]> {
    const plans = await this.ports.plans.list();
    if (plans.length === 0) return [MESSAGES.noPlans];
    const options = plans.map((p) => ({ label: p.name, plan: p }));
    const n = /^\s*(\d{1,2})\s*$/.exec(text)?.[1];
    const picked = n ? options[Number(n) - 1] : undefined;
    if (!picked)
      return [
        MESSAGES.invalid('that plan. Reply with a number'),
        planMenu(plans),
      ];
    return this.go(phoneE164, 'code', { ...d, planId: picked.plan.id }, [
      MESSAGES.askCode(planLabel(picked.plan)),
    ]);
  }

  /** Optional coupon / referral code before the payment link. */
  private async handleCode(
    phoneE164: string,
    d: OnboardingData,
    text: string,
  ): Promise<string[]> {
    const plans = await this.ports.plans.list();
    const plan = plans.find((p) => p.id === d.planId);
    if (!plan || !d.accountId) {
      return this.enterPlan(phoneE164, { ...d, planId: undefined }, []);
    }
    if (isSkip(text)) {
      // The coupon may have expired or been used up since it was checked.
      if (d.couponCode) {
        const still = await this.ports.codes.previewCoupon({
          code: d.couponCode,
          accountId: d.accountId,
          planId: plan.id,
        });
        if (!still.valid) {
          return this.go(
            phoneE164,
            'code',
            { ...d, couponCode: undefined, couponSummary: undefined },
            [
              `${still.message} Your coupon ${d.couponCode} was removed. Reply SKIP for the payment link at the full price, or type another code.`,
            ],
          );
        }
      }
      return this.sendLink(phoneE164, d, plan);
    }

    const code = normalizeCode(text);
    if (!code) {
      return [
        "That does not look like a code. Type the code exactly, or reply SKIP to get the payment link.",
      ];
    }

    const coupon = await this.ports.codes.previewCoupon({
      code,
      accountId: d.accountId,
      planId: plan.id,
    });
    if (coupon.valid) {
      if (d.couponCode && d.couponCode !== coupon.code) return [MESSAGES.oneCoupon];
      const couponSummary = `Coupon ${coupon.code}: ${coupon.percent}% off. ${rupees(coupon.original)} → ${rupees(coupon.payable)}`;
      return this.go(
        phoneE164,
        'code',
        { ...d, couponCode: coupon.code, couponSummary },
        [`✅ ${couponSummary}`, MESSAGES.anotherCode],
      );
    }
    // A real coupon that does not fit (expired, other plan, used up): say why.
    if (coupon.reason !== 'NOT_FOUND') {
      return [`${coupon.message} Try another code, or reply SKIP.`];
    }

    const referral = await this.ports.codes.applyReferral(d.accountId, code);
    if (!referral.ok) {
      return [`${referral.message} Check the code and type it again, or reply SKIP.`];
    }
    return this.go(phoneE164, 'code', { ...d, referralApplied: true }, [
      MESSAGES.referralSaved,
      MESSAGES.anotherCode,
    ]);
  }

  private async sendLink(
    phoneE164: string,
    d: OnboardingData,
    plan: PlanOption,
  ): Promise<string[]> {
    if (!d.accountId || !d.name || !d.email) {
      return this.go(phoneE164, 'name', d, [MESSAGES.askName]);
    }
    let url: string;
    try {
      ({ url } = await this.ports.payments.createLink({
        accountId: d.accountId,
        planId: plan.id,
        name: d.name,
        email: d.email,
        phoneE164,
        couponCode: d.couponCode,
      }));
    } catch (error) {
      const reason = error instanceof Error ? error.message : '';
      return [
        `I could not create the payment link right now${reason ? ` (${reason.slice(0, 100)})` : ''}. Please reply with the plan number again in a minute.`,
      ];
    }
    await this.save(phoneE164, 'payment', {
      ...d,
      planId: plan.id,
      paymentLinkUrl: url,
      retries: 0,
    });
    const price = d.couponSummary ? `\n${d.couponSummary}` : '';
    return [
      `${planLabel(plan)}${price}\n\nPay securely here (UPI, cards, net banking):\n${url}\n\nI will message you here as soon as the payment is confirmed. ✅`,
    ];
  }

  private async paymentFollowUp(
    phoneE164: string,
    d: OnboardingData,
    text: string,
  ): Promise<string[]> {
    const menu =
      'Still waiting for your payment ⏳\n1. I have paid\n2. Send the link again\n3. Change plan\n\nReply with a number, or CANCEL.';
    const choice = parseChoice(text, [
      { label: 'paid' },
      { label: 'link' },
      { label: 'plan' },
    ]);
    if (!choice) return [menu];

    if (choice.label === 'paid') {
      if (d.accountId && (await this.ports.accounts.isLicensed(d.accountId))) {
        const session = await this.ports.store.get(phoneE164);
        return this.completePaid(
          session ?? { phoneE164, state: 'payment', data: d },
        );
      }
      return [
        'I have not received the payment yet. It can take a minute after you pay. I will message you as soon as it arrives. ⏳',
      ];
    }
    if (choice.label === 'link') {
      return [
        d.paymentLinkUrl
          ? `Here is your payment link again:\n${d.paymentLinkUrl}`
          : menu,
      ];
    }
    // A coupon was checked for the old plan only: drop it rather than charge a stale price.
    const dropped = d.couponCode
      ? [`Your coupon ${d.couponCode} was removed. You can enter it again after choosing the plan.`]
      : [];
    return this.enterPlan(
      phoneE164,
      {
        ...d,
        paymentLinkUrl: undefined,
        couponCode: undefined,
        couponSummary: undefined,
      },
      dropped,
    );
  }
}
