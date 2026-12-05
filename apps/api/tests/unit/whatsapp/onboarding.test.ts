import { beforeEach, describe, expect, test } from 'bun:test';
import {
  formatDuration,
  formatRupees,
  matchState,
  parseChoice,
  parseEmail,
  parseYesNo,
  stateFromGstin,
} from '../../../src/modules/whatsapp/onboarding/parse';
import {
  MESSAGES,
  OnboardingService,
} from '../../../src/modules/whatsapp/onboarding/service';
import type {
  OnboardingData,
  OnboardingPorts,
  OnboardingSession,
  PlanOption,
} from '../../../src/modules/whatsapp/onboarding/types';

const PHONE = '+919811111111';

class Fake {
  sessions = new Map<string, OnboardingSession>();
  accounts = new Map<
    string,
    { id: string; name: string | null; email: string | null }
  >();
  businessesByAccount = new Set<string>();
  licensed = new Set<string>();
  created: { accountId: string; data: OnboardingData }[] = [];
  links: { planId: string; accountId: string; couponCode?: string }[] = [];
  coupons = new Map<
    string,
    | { valid: true; code: string; percent: number; original: string; discount: string; payable: string }
    | { valid: false; reason: string; message: string }
  >();
  referralCodes = new Set<string>();
  referralsApplied: { accountId: string; code: string }[] = [];
  plans: PlanOption[] = [
    {
      id: 'p1',
      name: 'Billing Baba Pro',
      durationDays: 365,
      price: '2999.0000',
    },
    { id: 'p2', name: 'Billing Baba Pro', durationDays: 90, price: '999.0000' },
  ];
  failBusiness: string | null = null;
  failLink = false;
  gstinOk = (g: string) => /^\d{2}[A-Z]{5}\d{4}[A-Z]\dZ\d$/.test(g);

  ports: OnboardingPorts = {
    store: {
      get: async (p) => structuredClone(this.sessions.get(p) ?? null),
      save: async (s) =>
        void this.sessions.set(s.phoneE164, structuredClone(s)),
      delete: async (p) => void this.sessions.delete(p),
      listAwaitingPayment: async () =>
        [...this.sessions.values()].filter((s) => s.state === 'payment'),
    },
    accounts: {
      findAccountId: async () => null,
      ensureAccount: async (phone, profile) => {
        const id = 'acc-1';
        this.accounts.set(phone, {
          id,
          name: profile.name,
          email: profile.email,
        });
        return id;
      },
      getProfile: async (id) =>
        [...this.accounts.values()].find((a) => a.id === id) ?? null,
      hasBusiness: async (id) => this.businessesByAccount.has(id),
      isLicensed: async (id) => this.licensed.has(id),
    },
    businesses: {
      create: async (accountId, _p, data) => {
        if (this.failBusiness) throw new Error(this.failBusiness);
        this.created.push({ accountId, data });
        this.businessesByAccount.add(accountId);
        return { id: 'biz-1', name: data.businessName ?? '' };
      },
    },
    plans: { list: async () => this.plans },
    payments: {
      createLink: async ({ accountId, planId, couponCode }) => {
        if (this.failLink) throw new Error('Razorpay is not configured');
        this.links.push(
          couponCode
            ? { planId, accountId, couponCode }
            : { planId, accountId },
        );
        return { url: 'https://rzp.io/i/TEST123' };
      },
    },
    codes: {
      previewCoupon: async ({ code }) =>
        this.coupons.get(code) ?? {
          valid: false,
          reason: 'NOT_FOUND',
          message: 'This coupon code is not valid.',
        },
      applyReferral: async (accountId, code) => {
        if (!this.referralCodes.has(code))
          return { ok: false, message: 'This referral code is not valid.' };
        if (this.referralsApplied.some((r) => r.accountId === accountId))
          return {
            ok: false,
            message: 'A referral code is already added to this account.',
          };
        this.referralsApplied.push({ accountId, code });
        return { ok: true };
      },
    },
    gstin: {
      validate: (g) => ({ valid: this.gstinOk(g), error: 'bad format' }),
    },
  };
}

let fake: Fake;
let svc: OnboardingService;
const say = async (text: string) => (await svc.handle(PHONE, text)) ?? [];
const last = (replies: string[]) => replies.at(-1) ?? '';

beforeEach(() => {
  fake = new Fake();
  svc = new OnboardingService(fake.ports);
});

describe('parsing helpers', () => {
  test('yes/no in English, Hinglish and numbers', () => {
    for (const y of ['1', 'yes', 'Haan', 'ok', 'हाँ'])
      expect(parseYesNo(y)).toBe(true);
    for (const n of ['2', 'no', 'nahi', 'नहीं'])
      expect(parseYesNo(n)).toBe(false);
    expect(parseYesNo('maybe')).toBeNull();
  });
  test('choice by number or label', () => {
    const o = [{ label: 'Retail shop' }, { label: 'Wholesale' }];
    expect(parseChoice('2', o)?.label).toBe('Wholesale');
    expect(parseChoice('retail', o)?.label).toBe('Retail shop');
    expect(parseChoice('9', o)).toBeNull();
    expect(parseChoice('', o)).toBeNull();
  });
  test('states by name, alias and prefix; GSTIN state', () => {
    expect(matchState('madhya pradesh')?.code).toBe('23');
    expect(matchState('MP')?.code).toBe('23');
    expect(matchState('maharash')?.code).toBe('27');
    expect(matchState('atlantis')).toBeNull();
    expect(stateFromGstin('23ABCDE1234F1Z5')?.name).toBe('Madhya Pradesh');
  });
  test('email, rupees and duration', () => {
    expect(parseEmail(' Raj@Shop.in ')).toBe('raj@shop.in');
    expect(parseEmail('not an email')).toBeNull();
    expect(formatRupees('2999.0000')).toBe('₹2,999');
    expect(formatDuration(365)).toBe('1 year');
    expect(formatDuration(90)).toBe('3 months');
    expect(formatDuration(30)).toBe('1 month');
    expect(formatDuration(730)).toBe('2 years');
  });
});

describe('new number: full journey', () => {
  test('welcome → details → confirm → plan → payment link → paid → business created', async () => {
    expect(await svc.start(PHONE, { kind: 'new_number' })).toEqual([
      MESSAGES.welcome,
    ]);
    expect(last(await say('1'))).toContain('What is your name?');
    expect(last(await say('Rajesh Sharma'))).toContain('business name');
    expect(last(await say('Sharma Traders'))).toContain(
      'What kind of business',
    );
    expect(last(await say('1'))).toContain('Which state');
    expect(last(await say('Madhya Pradesh'))).toContain('GSTIN');
    expect(last(await say('1'))).toContain('15-character');
    expect(last(await say('23ABCDE1234F1Z5'))).toContain('business address');
    expect(last(await say('Napier Town, Jabalpur'))).toContain('email');
    const confirm = last(await say('raj@shop.in'));
    expect(confirm).toContain('Business: Sharma Traders');
    expect(confirm).toContain('Type: Retail shop');
    expect(confirm).toContain('GSTIN: 23ABCDE1234F1Z5');

    const plans = last(await say('1'));
    expect(plans).toContain('1. Billing Baba Pro - 1 year - ₹2,999');
    expect(plans).toContain('2. Billing Baba Pro - 3 months - ₹999');
    expect(fake.created).toHaveLength(0); // business only after payment

    expect(last(await say('1'))).toContain('coupon code');
    const pay = last(await say('SKIP'));
    expect(pay).toContain('https://rzp.io/i/TEST123');
    expect(fake.links).toEqual([{ planId: 'p1', accountId: 'acc-1' }]);

    // payment arrives: the notifier completes the session
    fake.licensed.add('acc-1');
    const session = (await svc.hasSession(PHONE))!;
    const done = await svc.completePaid(session);
    expect(done.join('\n')).toContain(
      'Your business "Sharma Traders" is ready',
    );
    expect(fake.created[0]?.data).toMatchObject({
      gstin: '23ABCDE1234F1Z5',
      stateCode: '23',
      email: 'raj@shop.in',
    });
    expect(await svc.hasSession(PHONE)).toBeNull();
  });

  test('"I already use Billing Baba" explains how to link and keeps the menu usable', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    const reply = last(await say('2'));
    expect(reply).toContain('registered with');
    expect(reply).toContain('LINK');
    expect(reply).toContain('up to 3 numbers');
    expect((await svc.hasSession(PHONE))?.state).toBe('welcome');
    expect(last(await say('1'))).toContain('What is your name?');
  });

  test('typing something else at the menu shows the menu again', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    expect(await say('hello?')).toEqual([MESSAGES.welcome]);
  });

  test('"Learn more" keeps the session open', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    expect(last(await say('3'))).toContain('billingbaba.com');
    expect((await svc.hasSession(PHONE))?.state).toBe('welcome');
  });

  test('CANCEL at any step clears everything', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    await say('1');
    await say('Rajesh');
    expect(await say('cancel')).toEqual([MESSAGES.cancelled]);
    expect(await svc.hasSession(PHONE)).toBeNull();
  });

  test('no GST: skips GSTIN; address can be skipped', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    for (const t of ['1', 'Raj', 'Raj Store', '2', 'Goa']) await say(t);
    expect(last(await say('2'))).toContain('business address');
    expect(last(await say('skip'))).toContain('email');
    const confirm = last(await say('r@x.in'));
    expect(confirm).toContain('GSTIN: Not provided');
    expect(confirm).toContain('Address: Not provided');
  });
});

describe('validation and recovery', () => {
  beforeEach(async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    await say('1');
  });

  test('bad answers re-ask the same question and keep the session', async () => {
    expect(last(await say('x'))).toContain('did not understand your name');
    await say('Rajesh');
    expect(last(await say('a'))).toContain(
      'did not understand the business name',
    );
    await say('Raj Store');
    expect(last(await say('99'))).toContain('business type');
    expect((await svc.hasSession(PHONE))?.state).toBe('type');
  });

  test('unknown state and invalid GSTIN are re-asked', async () => {
    for (const t of ['Rajesh', 'Raj Store', '1']) await say(t);
    expect(last(await say('Atlantis'))).toContain('could not find that state');
    await say('Goa');
    await say('1');
    expect(last(await say('NOTAGSTIN'))).toContain('does not look right');
    expect((await svc.hasSession(PHONE))?.state).toBe('gstin');
  });

  test('GSTIN state overrides a different state and says so', async () => {
    for (const t of ['Rajesh', 'Raj Store', '1', 'Goa', '1']) await say(t);
    const reply = (await say('23ABCDE1234F1Z5')).join('\n');
    expect(reply).toContain('belongs to Madhya Pradesh');
    expect((await svc.hasSession(PHONE))?.data.stateCode).toBe('23');
  });

  test('invalid email is re-asked', async () => {
    for (const t of ['Rajesh', 'Raj Store', '1', 'Goa', '2', 'skip'])
      await say(t);
    expect(last(await say('nope'))).toContain('did not understand that email');
  });
});

describe('editing the summary', () => {
  test('choosing "change something" changes one field and returns to the summary', async () => {
    await svc.start(PHONE, { kind: 'new_number' });
    for (const t of [
      '1',
      'Raj',
      'Raj Store',
      '1',
      'Goa',
      '2',
      'skip',
      'r@x.in',
    ])
      await say(t);
    expect(last(await say('2'))).toContain('What would you like to change?');
    expect(last(await say('2'))).toContain('business name');
    const again = last(await say('New Raj Store'));
    expect(again).toContain('Business: New Raj Store');
    expect(again).toContain('Reply 1 to confirm');
  });
});

describe('plan and payment', () => {
  async function reachPlan() {
    await svc.start(PHONE, { kind: 'new_number' });
    for (const t of [
      '1',
      'Raj',
      'Raj Store',
      '1',
      'Goa',
      '2',
      'skip',
      'r@x.in',
      '1',
    ])
      await say(t);
  }

  test('an invalid plan choice re-shows the menu', async () => {
    await reachPlan();
    const r = (await say('9')).join('\n');
    expect(r).toContain('did not understand that plan');
    expect(r).toContain('Choose a plan');
  });

  test('payment link failure is reported and the plan menu stays', async () => {
    await reachPlan();
    fake.failLink = true;
    await say('1');
    expect(last(await say('skip'))).toContain(
      'could not create the payment link',
    );
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
  });

  test('no plans configured', async () => {
    fake.plans = [];
    await svc.start(PHONE, { kind: 'new_number' });
    for (const t of [
      '1',
      'Raj',
      'Raj Store',
      '1',
      'Goa',
      '2',
      'skip',
      'r@x.in',
    ])
      await say(t);
    expect(last(await say('1'))).toBe(MESSAGES.noPlans);
  });

  test('while waiting: resend link, not paid yet, change plan, paid', async () => {
    await reachPlan();
    await say('1');
    await say('skip');
    expect(last(await say('hello'))).toContain('Still waiting');
    expect(last(await say('2'))).toContain('https://rzp.io/i/TEST123');
    expect(last(await say('1'))).toContain('not received the payment yet');
    expect(last(await say('3'))).toContain('Choose a plan');
    await say('2');
    await say('skip');
    fake.licensed.add('acc-1');
    expect((await say('1')).join('\n')).toContain('Payment received');
    expect(await svc.hasSession(PHONE)).toBeNull();
  });

  test('business creation failure after payment is explained, payment stays safe', async () => {
    await reachPlan();
    await say('1');
    await say('skip');
    fake.failBusiness = 'This GSTIN is already registered to another business';
    fake.licensed.add('acc-1');
    const done = (await svc.completePaid((await svc.hasSession(PHONE))!)).join(
      '\n',
    );
    expect(done).toContain('Payment received');
    expect(done).toContain('could not create your business automatically');
    expect(done).toContain('licence is active');
    expect(await svc.hasSession(PHONE)).toBeNull();
  });
});

describe('plan labels', () => {
  test('names that already contain the duration are not repeated', async () => {
    fake.plans = [
      {
        id: 'a',
        name: 'Billing Baba Pro — 1 Month',
        durationDays: 30,
        price: '1000.0000',
      },
      {
        id: 'b',
        name: 'Billing Baba Pro — 1 Year',
        durationDays: 365,
        price: '9000.0000',
      },
    ];
    fake.accounts.set(PHONE, { id: 'acc-9', name: 'Mohan', email: 'm@x.in' });
    const menu = (
      await svc.start(PHONE, { kind: 'unlicensed_owner', accountId: 'acc-9' })
    ).join('\n');
    expect(menu).toContain('1. Billing Baba Pro — 1 Month - ₹1,000');
    expect(menu).toContain('2. Billing Baba Pro — 1 Year - ₹9,000');
    expect(menu).not.toContain('1 month - ₹');
    expect(last(await say('2'))).toContain(
      'Billing Baba Pro — 1 Year - ₹9,000',
    );
  });
});

describe('other entry points', () => {
  test('registered account without a business skips the name when known', async () => {
    fake.accounts.set(PHONE, { id: 'acc-9', name: 'Mohan', email: 'm@x.in' });
    const replies = await svc.start(PHONE, {
      kind: 'account_without_business',
      accountId: 'acc-9',
    });
    expect(replies.join('\n')).toContain('Welcome back, Mohan');
    expect((await svc.hasSession(PHONE))?.state).toBe('business');
  });

  test('unlicensed owner goes straight to plans (email known)', async () => {
    fake.accounts.set(PHONE, { id: 'acc-9', name: 'Mohan', email: 'm@x.in' });
    const replies = await svc.start(PHONE, {
      kind: 'unlicensed_owner',
      accountId: 'acc-9',
    });
    expect(replies.join('\n')).toContain('Choose a plan');
    await say('2');
    await say('skip');
    expect(fake.links).toEqual([{ planId: 'p2', accountId: 'acc-9' }]);
  });

  test('unlicensed owner without email is asked for it first', async () => {
    fake.accounts.set(PHONE, { id: 'acc-9', name: 'Mohan', email: null });
    const replies = await svc.start(PHONE, {
      kind: 'unlicensed_owner',
      accountId: 'acc-9',
    });
    expect(last(replies)).toContain('email');
    expect(last(await say('m@x.in'))).toContain('Choose a plan');
  });

  test('renewal does not create a second business', async () => {
    fake.accounts.set(PHONE, { id: 'acc-9', name: 'Mohan', email: 'm@x.in' });
    await svc.start(PHONE, { kind: 'unlicensed_owner', accountId: 'acc-9' });
    await say('1');
    await say('skip');
    fake.licensed.add('acc-9');
    await svc.completePaid((await svc.hasSession(PHONE))!);
    expect(fake.created).toHaveLength(0);
  });

  test('no session → handle returns null', async () => {
    expect(await svc.handle(PHONE, 'hi')).toBeNull();
  });
});

describe('coupon and referral codes', () => {
  async function reachCode() {
    await svc.start(PHONE, { kind: 'new_number' });
    for (const t of ['1', 'Raj', 'Raj Store', '1', 'Goa', '2', 'skip', 'r@x.in', '1'])
      await say(t);
    return say('1');
  }
  const SAVE20 = {
    valid: true as const,
    code: 'SAVE20',
    percent: 20,
    original: '2999.00',
    discount: '599.80',
    payable: '2399.20',
  };

  test('plan choice asks for a code', async () => {
    const r = last(await reachCode());
    expect(r).toContain('coupon');
    expect(r).toContain('SKIP');
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
    expect(fake.links).toHaveLength(0);
  });

  test('SKIP sends the link without a coupon', async () => {
    await reachCode();
    expect(last(await say('skip'))).toContain('https://rzp.io/i/TEST123');
    expect(fake.links).toEqual([{ planId: 'p1', accountId: 'acc-1' }]);
  });

  test('valid coupon shows the discount, then the link on SKIP', async () => {
    fake.coupons.set('SAVE20', SAVE20);
    await reachCode();
    const r = (await say(' save20 ')).join('\n');
    expect(r).toContain('20% off');
    expect(r).toContain('₹2,999');
    expect(r).toContain('₹2,399');
    const pay = (await say('SKIP')).join('\n');
    expect(pay).toContain('Coupon SAVE20');
    expect(pay).toContain('https://rzp.io/i/TEST123');
    expect(fake.links).toEqual([
      { planId: 'p1', accountId: 'acc-1', couponCode: 'SAVE20' },
    ]);
  });

  test('a coupon that stopped working before SKIP is removed, then the link is at full price', async () => {
    fake.coupons.set('SAVE20', SAVE20);
    await reachCode();
    await say('SAVE20');
    fake.coupons.set('SAVE20', {
      valid: false,
      reason: 'LIMIT_REACHED',
      message: 'This coupon has been fully used.',
    });
    const r = (await say('SKIP')).join('\n');
    expect(r).toContain('This coupon has been fully used.');
    expect(r).toContain('SAVE20 was removed');
    expect(fake.links).toHaveLength(0);
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
    expect(last(await say('SKIP'))).toContain('https://rzp.io/i/TEST123');
    expect(fake.links).toEqual([{ planId: 'p1', accountId: 'acc-1' }]);
  });

  test('coupon not valid for this plan keeps the step and is not tried as referral', async () => {
    fake.coupons.set('YEARLY', {
      valid: false,
      reason: 'PLAN_NOT_ELIGIBLE',
      message: 'This coupon is not valid for the selected plan.',
    });
    fake.referralCodes.add('YEARLY');
    await reachCode();
    expect(last(await say('YEARLY'))).toContain(
      'This coupon is not valid for the selected plan.',
    );
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
    expect(fake.referralsApplied).toHaveLength(0);
  });

  test('a code that is not a coupon is tried as a referral code', async () => {
    fake.referralCodes.add('RAJ7K2');
    await reachCode();
    expect((await say('raj7k2')).join(' ')).toContain('Referral code saved');
    expect(fake.referralsApplied).toEqual([
      { accountId: 'acc-1', code: 'RAJ7K2' },
    ]);
    expect((await svc.hasSession(PHONE))?.data.referralApplied).toBe(true);
    expect(last(await say('skip'))).toContain('https://rzp.io/i/TEST123');
  });

  test('neither a coupon nor a referral code', async () => {
    await reachCode();
    const r = last(await say('NOPE99'));
    expect(r).toContain('This referral code is not valid.');
    expect(r).toContain('SKIP');
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
  });

  test('a second coupon is refused, a referral can still be added', async () => {
    fake.coupons.set('SAVE20', SAVE20);
    fake.coupons.set('SAVE10', { ...SAVE20, code: 'SAVE10', percent: 10 });
    fake.referralCodes.add('RAJ7K2');
    await reachCode();
    await say('SAVE20');
    expect(last(await say('SAVE10'))).toContain('Only one coupon');
    expect((await say('RAJ7K2')).join(' ')).toContain('Referral code saved');
    await say('skip');
    expect(fake.links[0]?.couponCode).toBe('SAVE20');
  });

  test('changing plan while waiting for payment drops the coupon', async () => {
    fake.coupons.set('SAVE20', SAVE20);
    await reachCode();
    await say('SAVE20');
    await say('skip');
    const r = (await say('3')).join('\n');
    expect(r).toContain('coupon SAVE20 was removed');
    expect(r).toContain('Choose a plan');
    expect((await svc.hasSession(PHONE))?.data.couponCode).toBeUndefined();
    await say('2');
    await say('skip');
    expect(fake.links.at(-1)).toEqual({ planId: 'p2', accountId: 'acc-1' });
  });

  test('payment link failure with a coupon keeps the code step', async () => {
    fake.coupons.set('SAVE20', SAVE20);
    await reachCode();
    await say('SAVE20');
    fake.failLink = true;
    expect(last(await say('skip'))).toContain(
      'could not create the payment link',
    );
    expect((await svc.hasSession(PHONE))?.state).toBe('code');
    expect((await svc.hasSession(PHONE))?.data.couponCode).toBe('SAVE20');
  });
});
