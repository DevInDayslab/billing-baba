import { beforeEach, describe, expect, test } from 'bun:test';
import {
  AccessService,
  type IdentityStore,
} from '../../../src/modules/whatsapp/identity';

class FakeIdentityStore implements IdentityStore {
  accounts = new Map<string, string>(); // phone -> accountId
  identities = new Map<
    string,
    { accountId: string; activeBusinessId: string | null }
  >();
  revoked = new Set<string>();
  owned = new Map<string, { id: string; name: string }[]>();
  licensed = new Set<string>();
  activations = 0;

  async findAccountIdByPhone(p: string) {
    return this.accounts.get(p) ?? null;
  }
  async findActiveIdentity(p: string) {
    return this.identities.get(p) ?? null;
  }
  async activateIdentity(p: string, accountId: string) {
    this.activations++;
    this.identities.set(p, { accountId, activeBusinessId: null });
  }
  async listIdentities(accountId: string) {
    return [...this.identities.entries()]
      .filter(([, v]) => v.accountId === accountId)
      .map(([phone], i) => ({
        id: `i${i}`,
        phoneE164: phone,
        linkedAt: new Date(i),
      }));
  }
  async hasRevokedIdentity(p: string) {
    return this.revoked.has(p);
  }
  async revokeIdentity(p: string) {
    this.identities.delete(p);
    this.revoked.add(p);
  }
  async setActiveBusiness(p: string, b: string) {
    const identity = this.identities.get(p);
    if (identity) identity.activeBusinessId = b;
  }
  async listOwnedBusinesses(a: string) {
    return this.owned.get(a) ?? [];
  }
  async isLicensed(a: string) {
    return this.licensed.has(a);
  }
}

const PHONE = '+919811111111';
let store: FakeIdentityStore;
const access = () => new AccessService(store);

beforeEach(() => {
  store = new FakeIdentityStore();
});

describe('AccessService: who is recognised', () => {
  test('a number with no Billing Baba account → onboarding', async () => {
    expect(await access().resolve('+910000000000')).toEqual({
      kind: 'unknown_number',
    });
    expect(store.activations).toBe(0);
  });

  test('a registered number is recognised automatically, no code needed', async () => {
    store.accounts.set(PHONE, 'acc1');
    store.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    store.licensed.add('acc1');
    expect(await access().resolve(PHONE)).toEqual({
      kind: 'allowed',
      accountId: 'acc1',
      businessId: 'b1',
      businessName: 'Shop',
      role: 'owner',
    });
    // linked on first contact, and not re-created on the next message
    expect(store.identities.get(PHONE)?.accountId).toBe('acc1');
    await access().resolve(PHONE);
    expect(store.activations).toBe(1);
  });

  test('an owner who switched WhatsApp access off is not silently re-enabled', async () => {
    store.accounts.set(PHONE, 'acc1');
    store.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    store.licensed.add('acc1');
    await access().resolve(PHONE);
    await store.revokeIdentity(PHONE);
    expect(await access().resolve(PHONE)).toEqual({ kind: 'access_disabled' });
    expect(store.identities.size).toBe(0);
  });
});

describe('AccessService: number limit', () => {
  test('a registered number cannot auto-link once the account already has 3 numbers', async () => {
    store.accounts.set(PHONE, 'acc1');
    store.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    store.licensed.add('acc1');
    for (const p of ['+911111111111', '+912222222222', '+913333333333']) {
      store.identities.set(p, { accountId: 'acc1', activeBusinessId: null });
    }
    expect(await access().resolve(PHONE)).toEqual({ kind: 'number_limit' });
    expect(store.identities.has(PHONE)).toBe(false);
  });

  test('a linked secondary number works for the account it was linked to', async () => {
    store.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    store.licensed.add('acc1');
    store.identities.set('+914444444444', {
      accountId: 'acc1',
      activeBusinessId: null,
    });
    const decision = await access().resolve('+914444444444');
    expect(decision.kind === 'allowed' && decision.accountId).toBe('acc1');
  });
});

describe('AccessService: what a recognised number may do', () => {
  beforeEach(() => {
    store.accounts.set(PHONE, 'acc1');
  });

  test('not an owner of any business', async () => {
    expect((await access().resolve(PHONE)).kind).toBe('not_owner');
  });

  test('owner without a paid licence is refused', async () => {
    store.owned.set('acc1', [{ id: 'b1', name: 'Shop' }]);
    expect((await access().resolve(PHONE)).kind).toBe('not_licensed');
  });

  test('several businesses: must choose, then remembered', async () => {
    store.owned.set('acc1', [
      { id: 'b1', name: 'A' },
      { id: 'b2', name: 'B' },
    ]);
    store.licensed.add('acc1');
    expect((await access().resolve(PHONE)).kind).toBe('needs_business_choice');
    await store.setActiveBusiness(PHONE, 'b2');
    const decision = await access().resolve(PHONE);
    expect(decision.kind === 'allowed' && decision.businessId).toBe('b2');
  });

  test('a stale active business falls back to the owned list', async () => {
    store.owned.set('acc1', [{ id: 'b1', name: 'A' }]);
    store.licensed.add('acc1');
    store.identities.set(PHONE, {
      accountId: 'acc1',
      activeBusinessId: 'gone',
    });
    const decision = await access().resolve(PHONE);
    expect(decision.kind === 'allowed' && decision.businessId).toBe('b1');
  });

  test('licence is checked on every message, not cached from linking', async () => {
    store.owned.set('acc1', [{ id: 'b1', name: 'A' }]);
    store.licensed.add('acc1');
    expect((await access().resolve(PHONE)).kind).toBe('allowed');
    store.licensed.delete('acc1');
    expect((await access().resolve(PHONE)).kind).toBe('not_licensed');
  });
});
