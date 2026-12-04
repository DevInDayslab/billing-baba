import { eq } from 'drizzle-orm';
import type { FastifyBaseLogger } from 'fastify';
import type { AppConfig } from '../../../config/app_config';
import type { Database } from '../../../db/client';
import { accounts } from '../../../db/schema/identity/tables';
import { waOnboarding } from '../../../db/schema/whatsapp/tables';
import { validate as validateGstin } from '../../../shared/utils/gstin-validator';
import { AuthRepository } from '../../auth/auth.repository';
import {
  resolveIndianTenDigitMobile,
  toAccountPhone,
} from '../../auth/msg91-widget.service';
import { createBusinessBodySchema } from '../../business/business.schema';
import { BusinessService } from '../../business/business.service';
import { CouponService } from '../../coupons/coupon.service';
import { ReferralService } from '../../referrals/referral.service';
import { SubscriptionRepository } from '../../subscription/subscription.repository';
import { SubscriptionService } from '../../subscription/subscription.service';
import { IdentityRepository } from '../identity.repository';
import type {
  OnboardingData,
  OnboardingPorts,
  OnboardingSession,
  OnboardingState,
  OnboardingStore,
} from './types';

export class DbOnboardingStore implements OnboardingStore {
  constructor(private readonly db: Database) {}

  async get(phoneE164: string): Promise<OnboardingSession | null> {
    const [row] = await this.db
      .select()
      .from(waOnboarding)
      .where(eq(waOnboarding.phoneE164, phoneE164))
      .limit(1);
    return row ? toSession(row) : null;
  }

  async save(session: OnboardingSession): Promise<void> {
    await this.db
      .insert(waOnboarding)
      .values({
        phoneE164: session.phoneE164,
        state: session.state,
        data: session.data,
      })
      .onConflictDoUpdate({
        target: waOnboarding.phoneE164,
        set: {
          state: session.state,
          data: session.data,
          updatedAt: new Date(),
        },
      });
  }

  async delete(phoneE164: string): Promise<void> {
    await this.db
      .delete(waOnboarding)
      .where(eq(waOnboarding.phoneE164, phoneE164));
  }

  async listAwaitingPayment(): Promise<OnboardingSession[]> {
    const rows = await this.db
      .select()
      .from(waOnboarding)
      .where(eq(waOnboarding.state, 'payment'));
    return rows.map(toSession);
  }
}

function toSession(row: {
  phoneE164: string;
  state: string;
  data: unknown;
}): OnboardingSession {
  return {
    phoneE164: row.phoneE164,
    state: row.state as OnboardingState,
    data: (row.data ?? {}) as OnboardingData,
  };
}

/** Wires the onboarding conversation to the real account, business and payment code. */
export function createOnboardingPorts(
  db: Database,
  config: AppConfig,
  log?: FastifyBaseLogger,
): OnboardingPorts {
  const auth = new AuthRepository(db);
  const identity = new IdentityRepository(db);
  const subscriptions = new SubscriptionService(config);

  return {
    store: new DbOnboardingStore(db),

    accounts: {
      findAccountId: (phone) => identity.findAccountIdByPhone(phone),

      async ensureAccount(phoneE164, profile) {
        const existingId = await identity.findAccountIdByPhone(phoneE164);
        if (existingId) {
          await db
            .update(accounts)
            .set({
              name: profile.name,
              email: profile.email,
              updatedAt: new Date(),
            })
            .where(eq(accounts.id, existingId));
          return existingId;
        }
        const tenDigit = resolveIndianTenDigitMobile(phoneE164);
        if (!tenDigit) {
          throw new Error(
            'Only Indian mobile numbers can register on WhatsApp for now',
          );
        }
        const created = await auth.createAccount(
          toAccountPhone(tenDigit),
          profile.name,
        );
        await db
          .update(accounts)
          .set({ email: profile.email, updatedAt: new Date() })
          .where(eq(accounts.id, created.id));
        return created.id;
      },

      async getProfile(accountId) {
        const account = await auth.findAccountById(accountId);
        return account ? { name: account.name, email: account.email } : null;
      },
      async hasBusiness(accountId) {
        return (await identity.listOwnedBusinesses(accountId)).length > 0;
      },
      isLicensed: (accountId) => identity.isLicensed(accountId),
    },

    businesses: {
      async create(accountId, phoneE164, data) {
        const account = await auth.findAccountById(accountId);
        const body = createBusinessBodySchema.parse({
          name: data.businessName,
          owner_name: data.name,
          email: data.email,
          gstin: data.gstin,
          business_type: data.businessType,
          state: data.stateName,
          state_code: data.stateCode,
          address: data.address,
        });
        const result = await new BusinessService(config).createBusiness(
          accountId,
          account?.phone ?? phoneE164.replace(/^\+/, ''),
          body,
        );
        return { id: result.id, name: data.businessName ?? 'Your business' };
      },
    },

    plans: {
      async list() {
        const rows = await new SubscriptionRepository(db).getPurchasablePlans();
        return rows.map((r) => ({
          id: r.id,
          name: r.name,
          durationDays: r.durationDays,
          price: String(r.price),
        }));
      },
    },

    payments: {
      async createLink({ accountId, planId, couponCode }) {
        const { url } = await subscriptions.createPaymentLink(
          { accountId, planId, couponCode },
          log,
        );
        return { url };
      },
    },

    codes: {
      async previewCoupon({ code, accountId, planId }) {
        const plan = await new SubscriptionRepository(db).getPlanById(planId);
        if (!plan) {
          return {
            valid: false,
            reason: 'PLAN_NOT_FOUND',
            message: 'That plan is not available any more.',
          };
        }
        const preview = await new CouponService(db).preview({
          code,
          accountId,
          planCatalogId: plan.id,
          planPrice: String(plan.price),
        });
        if (!preview.valid) {
          return {
            valid: false,
            reason: preview.reason,
            message: preview.message,
          };
        }
        return {
          valid: true,
          code: preview.code,
          percent: preview.discountPercent,
          original: preview.originalAmount,
          discount: preview.discountAmount,
          payable: preview.payableAmount,
        };
      },
      async applyReferral(accountId, code) {
        try {
          await new ReferralService(db).apply(accountId, code);
          return { ok: true };
        } catch (error) {
          return {
            ok: false,
            message:
              error instanceof Error && error.message
                ? error.message
                : 'This referral code cannot be used.',
          };
        }
      },
    },

    gstin: { validate: (value) => validateGstin(value) },
  };
}
