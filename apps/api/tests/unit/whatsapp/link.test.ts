import { beforeEach, describe, expect, test } from 'bun:test';
import { MAX_LINKED_NUMBERS } from '../../../src/modules/whatsapp/identity';
import {
  hashCode,
  LinkService,
  type LinkStore,
  parseLinkCommand,
} from '../../../src/modules/whatsapp/link';

type Code = {
  id: string;
  accountId: string;
  hash: string;
  expiresAt: Date;
  used: boolean;
};

class FakeLinks implements LinkStore {
  codes: Code[] = [];
  async createLinkCode(accountId: string, codeHash: string, expiresAt: Date) {
    for (const c of this.codes) if (c.accountId === accountId) c.used = true;
    this.codes.push({
      id: `c${this.codes.length}`,
      accountId,
      hash: codeHash,
      expiresAt,
      used: false,
    });
  }
  async findLinkCodeByHash(codeHash: string, now: Date) {
    const c = this.codes.find(
      (x) => x.hash === codeHash && !x.used && x.expiresAt > now,
    );
    return c ? { id: c.id, accountId: c.accountId } : null;
  }
  async consumeLinkCode(id: string) {
    const c = this.codes.find((x) => x.id === id);
    if (c) c.used = true;
  }
}

class FakeIdentities {
  rows = new Map<string, string>(); // phone -> accountId
  async listIdentities(accountId: string) {
    return [...this.rows.entries()]
      .filter(([, a]) => a === accountId)
      .map(([phoneE164], i) => ({
        id: `i${i}`,
        phoneE164,
        linkedAt: new Date(i),
      }));
  }
  async findActiveIdentity(phone: string) {
    const a = this.rows.get(phone);
    return a ? { accountId: a, activeBusinessId: null } : null;
  }
  async activateIdentity(phone: string, accountId: string) {
    this.rows.set(phone, accountId);
  }
}

let links: FakeLinks;
let ids: FakeIdentities;
let clock: Date;
let svc: LinkService;
const NEW = '+919000000001';

beforeEach(() => {
  links = new FakeLinks();
  ids = new FakeIdentities();
  clock = new Date('2026-11-29T10:00:00Z');
  svc = new LinkService(links, ids, () => clock);
});

const makeCode = async (account = 'acc1') => {
  const r = await svc.createCode(account);
  if (r.kind !== 'created') throw new Error('expected a code');
  return r.code;
};

describe('parseLinkCommand', () => {
  test('accepts the command in common forms', () => {
    expect(parseLinkCommand('LINK 12345678')).toBe('12345678');
    expect(parseLinkCommand(' link-00012345 ')).toBe('00012345');
    expect(parseLinkCommand('Link:12345678')).toBe('12345678');
  });
  test('rejects everything else', () => {
    expect(parseLinkCommand('link 1234567')).toBeNull();
    expect(parseLinkCommand('link 123456789')).toBeNull();
    expect(parseLinkCommand('please link 12345678')).toBeNull();
    expect(parseLinkCommand(undefined)).toBeNull();
  });
});

describe('creating a code (in the app)', () => {
  test('gives an 8-digit code, valid for 10 minutes, stored only as a hash', async () => {
    const r = await svc.createCode('acc1');
    expect(r.kind).toBe('created');
    if (r.kind !== 'created') return;
    expect(r.code).toMatch(/^\d{8}$/);
    expect(r.expiresAt.getTime() - clock.getTime()).toBe(10 * 60_000);
    expect(links.codes[0]?.hash).toBe(hashCode(r.code));
    expect(links.codes[0]?.hash).not.toContain(r.code);
    expect(r.max).toBe(MAX_LINKED_NUMBERS);
  });

  test('is refused when the account already has the maximum numbers', async () => {
    for (const p of ['+911', '+912', '+913']) ids.rows.set(p, 'acc1');
    expect((await svc.createCode('acc1')).kind).toBe('limit_reached');
    expect(links.codes).toHaveLength(0);
  });

  test('a new code cancels the previous one', async () => {
    const first = await makeCode();
    const second = await makeCode();
    if (first !== second)
      expect((await svc.redeem(NEW, first)).kind).toBe('invalid_code');
    expect((await svc.redeem(NEW, second)).kind).toBe('linked');
  });
});

describe('redeeming a code (from the new WhatsApp number)', () => {
  test('links the number to the code owner’s account, once', async () => {
    const code = await makeCode();
    expect(await svc.redeem(NEW, code)).toEqual({
      kind: 'linked',
      accountId: 'acc1',
    });
    expect(ids.rows.get(NEW)).toBe('acc1');
    expect((await svc.redeem('+919000000002', code)).kind).toBe('invalid_code'); // single use
  });

  test('wrong code, expired code', async () => {
    expect((await svc.redeem(NEW, '00000000')).kind).toBe('invalid_code');
    const code = await makeCode();
    clock = new Date(clock.getTime() + 11 * 60_000);
    expect((await svc.redeem(NEW, code)).kind).toBe('invalid_code');
    expect(ids.rows.size).toBe(0);
  });

  test('five wrong guesses lock that sender; the right code then no longer works for it', async () => {
    const code = await makeCode();
    for (let i = 0; i < 5; i++)
      expect((await svc.redeem(NEW, '11111111')).kind).toBe('invalid_code');
    expect((await svc.redeem(NEW, code)).kind).toBe('too_many_attempts');
    // someone else's number is unaffected
    expect((await svc.redeem('+919000000002', code)).kind).toBe('linked');
    // the lock expires after an hour
    clock = new Date(clock.getTime() + 61 * 60_000);
    const fresh = await makeCode('acc2');
    expect((await svc.redeem(NEW, fresh)).kind).toBe('linked');
  });

  test('the limit is enforced again at redeem time and the code is kept', async () => {
    const code = await makeCode();
    for (const p of ['+911', '+912', '+913']) ids.rows.set(p, 'acc1');
    expect(await svc.redeem(NEW, code)).toEqual({
      kind: 'limit_reached',
      max: MAX_LINKED_NUMBERS,
    });
    expect(links.codes[0]?.used).toBe(false);
    expect(ids.rows.has(NEW)).toBe(false);
  });

  test('a number linked to a different account must be unlinked first', async () => {
    ids.rows.set(NEW, 'other-account');
    const code = await makeCode();
    expect((await svc.redeem(NEW, code)).kind).toBe('already_linked_elsewhere');
    expect(ids.rows.get(NEW)).toBe('other-account');
  });

  test('re-linking a number that is already on the account is harmless', async () => {
    ids.rows.set(NEW, 'acc1');
    const code = await makeCode();
    expect((await svc.redeem(NEW, code)).kind).toBe('linked');
    expect((await ids.listIdentities('acc1')).length).toBe(1);
  });

  test('exactly 3 numbers fit, a 4th does not', async () => {
    for (const p of ['+919000000011', '+919000000012', '+919000000013']) {
      expect((await svc.redeem(p, await makeCode())).kind).toBe('linked');
    }
    expect((await svc.createCode('acc1')).kind).toBe('limit_reached');
  });
});
