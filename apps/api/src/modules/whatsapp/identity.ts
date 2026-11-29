/** An account may use the assistant from at most this many WhatsApp numbers (the registered one counts). */
export const MAX_LINKED_NUMBERS = 3;

/** Everything the identity logic needs from storage (interface so it can be tested with fakes). */
export interface IdentityStore {
  /** Account whose login phone matches this WhatsApp number (any stored format). */
  findAccountIdByPhone(phoneE164: string): Promise<string | null>;
  findActiveIdentity(
    phoneE164: string,
  ): Promise<{ accountId: string; activeBusinessId: string | null } | null>;
  activateIdentity(phoneE164: string, accountId: string): Promise<void>;
  /** Active linked numbers for an account, oldest first. */
  listIdentities(
    accountId: string,
  ): Promise<{ id: string; phoneE164: string; linkedAt: Date }[]>;
  /** True when the owner turned WhatsApp access off for this number (never silently re-enabled). */
  hasRevokedIdentity(phoneE164: string): Promise<boolean>;
  revokeIdentity(phoneE164: string): Promise<void>;
  setActiveBusiness(phoneE164: string, businessId: string): Promise<void>;
  /** Businesses where this account is an active OWNER. */
  listOwnedBusinesses(
    accountId: string,
  ): Promise<{ id: string; name: string }[]>;
  /** Whether the account holds a valid paid licence. */
  isLicensed(accountId: string): Promise<boolean>;
}

export type AccessDecision =
  | {
      kind: 'allowed';
      accountId: string;
      businessId: string;
      businessName: string;
      role: 'owner';
    }
  | { kind: 'unknown_number' } // no Billing Baba account for this number → onboarding
  | { kind: 'access_disabled' } // owner switched WhatsApp access off for this number
  | { kind: 'number_limit' } // the account already has the maximum linked numbers
  | { kind: 'not_owner'; accountId: string } // registered, but owns no business
  | { kind: 'not_licensed'; accountId: string } // owner without an active paid licence
  | {
      kind: 'needs_business_choice';
      businesses: { id: string; name: string }[];
    };

/**
 * Decides who may use the assistant: a registered, licensed business OWNER.
 * A number that matches an account is linked automatically on first contact.
 * Services called later do not re-check licence or role, so this gate (and the
 * tool registry) is the only enforcement point for WhatsApp.
 */
export class AccessService {
  constructor(private readonly store: IdentityStore) {}

  async resolve(phoneE164: string): Promise<AccessDecision> {
    let identity = await this.store.findActiveIdentity(phoneE164);
    if (!identity) {
      const accountId = await this.store.findAccountIdByPhone(phoneE164);
      if (!accountId) return { kind: 'unknown_number' };
      // Registered number: recognised automatically (WhatsApp authenticates the
      // sender, and the app's own login trusts the same phone). Only an explicit
      // opt-out blocks it.
      if (await this.store.hasRevokedIdentity(phoneE164)) {
        return { kind: 'access_disabled' };
      }
      if (
        (await this.store.listIdentities(accountId)).length >=
        MAX_LINKED_NUMBERS
      ) {
        return { kind: 'number_limit' };
      }
      await this.store.activateIdentity(phoneE164, accountId);
      identity = { accountId, activeBusinessId: null };
    }

    const owned = await this.store.listOwnedBusinesses(identity.accountId);
    if (owned.length === 0)
      return { kind: 'not_owner', accountId: identity.accountId };

    if (!(await this.store.isLicensed(identity.accountId))) {
      return { kind: 'not_licensed', accountId: identity.accountId };
    }

    const chosen =
      owned.find((b) => b.id === identity.activeBusinessId) ??
      (owned.length === 1 ? owned[0] : undefined);
    if (!chosen) return { kind: 'needs_business_choice', businesses: owned };

    return {
      kind: 'allowed',
      accountId: identity.accountId,
      businessId: chosen.id,
      businessName: chosen.name,
      role: 'owner',
    };
  }
}
