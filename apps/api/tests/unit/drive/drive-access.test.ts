import { beforeEach, describe, expect, test } from 'bun:test';
import {
  DRIVE_READ_ONLY_GRACE_DAYS,
  DriveAccessService,
  type DriveAccessStore,
} from '../../../src/modules/drive/drive-access';
import type { AppError } from '../../../src/shared/errors/app-error';

const BIZ = 'biz-1';
const OWNER = 'acc-owner';
const STAFF = 'acc-staff';
const OUTSIDER = 'acc-outsider';

class FakeAccessStore implements DriveAccessStore {
  grants = new Set<string>();
  members = new Map<string, { name: string; phone: string; role: string }>([
    [STAFF, { name: 'Sunil', phone: '+919800000001', role: 'staff' }],
  ]);
  async hasGrant(businessId: string, accountId: string) {
    return this.grants.has(`${businessId}:${accountId}`);
  }
  async setGrant(
    businessId: string,
    accountId: string,
    _grantedBy: string,
    enabled: boolean,
  ) {
    const key = `${businessId}:${accountId}`;
    if (enabled) this.grants.add(key);
    else this.grants.delete(key);
  }
  async isActiveMember(_businessId: string, accountId: string) {
    return this.members.has(accountId);
  }
  async listMembers(businessId: string) {
    return [...this.members.entries()].map(([accountId, m]) => ({
      accountId,
      ...m,
      hasAccess: this.grants.has(`${businessId}:${accountId}`),
    }));
  }
}

let store: FakeAccessStore;
let licensed: boolean;
let expiresAt: string | null;
let service: DriveAccessService;

const NOW = new Date('2026-12-04T12:00:00.000Z');
const daysAgo = (d: number) =>
  new Date(NOW.getTime() - d * 86_400_000).toISOString();

beforeEach(() => {
  store = new FakeAccessStore();
  licensed = true;
  expiresAt = null;
  service = new DriveAccessService(
    store,
    {
      resolveOwnerAccountIdForBusiness: async (b) => (b === BIZ ? OWNER : null),
      getAccountEntitlements: async () => ({ licensed, expiresAt }),
    },
    () => NOW,
  );
});

const code = async (p: Promise<unknown>) => {
  try {
    await p;
    return 'ok';
  } catch (error) {
    return (error as AppError).code;
  }
};

describe('DriveAccessService.resolve', () => {
  test('the owner uses their own Drive', async () => {
    expect(
      await service.resolve({ accountId: OWNER, businessId: BIZ }, 'write'),
    ).toEqual({
      scope: { accountId: OWNER, businessId: BIZ },
      isOwner: true,
      readOnlyUntil: null,
    });
  });

  test('a member without access is refused', async () => {
    expect(
      await code(
        service.resolve({ accountId: STAFF, businessId: BIZ }, 'read'),
      ),
    ).toBe('DRIVE_ACCESS_DENIED');
  });

  test("a member with access uses the owner's Drive", async () => {
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, true);
    expect(
      await service.resolve({ accountId: STAFF, businessId: BIZ }, 'write'),
    ).toEqual({
      scope: { accountId: OWNER, businessId: BIZ },
      isOwner: false,
      readOnlyUntil: null,
    });
  });

  test('revoking access takes effect at once', async () => {
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, true);
    await service.setAccess(
      { accountId: OWNER, businessId: BIZ },
      STAFF,
      false,
    );
    expect(
      await code(
        service.resolve({ accountId: STAFF, businessId: BIZ }, 'read'),
      ),
    ).toBe('DRIVE_ACCESS_DENIED');
  });

  test('an unlicensed business is refused with the licence error', async () => {
    licensed = false;
    expect(
      await code(
        service.resolve({ accountId: OWNER, businessId: BIZ }, 'read'),
      ),
    ).toBe('LICENSE_REQUIRED');
  });

  test('an unknown business is not found', async () => {
    expect(
      await code(
        service.resolve({ accountId: OWNER, businessId: 'nope' }, 'read'),
      ),
    ).toBe('BUSINESS_NOT_FOUND');
  });
});

describe('DriveAccessService.status', () => {
  test('reports licence and access without throwing', async () => {
    licensed = false;
    expect(await service.status({ accountId: STAFF, businessId: BIZ })).toEqual(
      {
        licensed: false,
        hasAccess: false,
        isOwner: false,
        readOnly: false,
        readOnlyUntil: null,
      },
    );
    licensed = true;
    expect(await service.status({ accountId: OWNER, businessId: BIZ })).toEqual(
      {
        licensed: true,
        hasAccess: true,
        isOwner: true,
        readOnly: false,
        readOnlyUntil: null,
      },
    );
  });
});

describe('view-only window after the plan ends', () => {
  const OWNER_WHO = { accountId: OWNER, businessId: BIZ };

  test('within 45 days of expiry the owner can read, until expiry + 45 days', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    const r = await service.resolve(OWNER_WHO, 'read');
    expect(r.scope).toEqual({ accountId: OWNER, businessId: BIZ });
    expect(r.readOnlyUntil?.toISOString()).toBe(
      new Date(
        Date.parse(expiresAt) + DRIVE_READ_ONLY_GRACE_DAYS * 86_400_000,
      ).toISOString(),
    );
    expect(DRIVE_READ_ONLY_GRACE_DAYS).toBe(45);
  });

  test('within the window writing is refused as read-only', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    expect(await code(service.resolve(OWNER_WHO, 'write'))).toBe(
      'DRIVE_READ_ONLY',
    );
  });

  test('a member with access can read in the window but not write', async () => {
    await service.setAccess(OWNER_WHO, STAFF, true);
    licensed = false;
    expiresAt = daysAgo(10);
    const staff = { accountId: STAFF, businessId: BIZ };
    expect(await code(service.resolve(staff, 'read'))).toBe('ok');
    expect(await code(service.resolve(staff, 'write'))).toBe('DRIVE_READ_ONLY');
  });

  test('a member without access is still refused in the window', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    expect(
      await code(
        service.resolve({ accountId: STAFF, businessId: BIZ }, 'read'),
      ),
    ).toBe('DRIVE_ACCESS_DENIED');
  });

  test('after 45 days even reading is refused', async () => {
    licensed = false;
    expiresAt = daysAgo(45);
    expect(await code(service.resolve(OWNER_WHO, 'read'))).toBe(
      'LICENSE_REQUIRED',
    );
    expiresAt = daysAgo(46);
    expect(await code(service.resolve(OWNER_WHO, 'read'))).toBe(
      'LICENSE_REQUIRED',
    );
  });

  test('no expiry date means no window', async () => {
    licensed = false;
    expiresAt = null;
    expect(await code(service.resolve(OWNER_WHO, 'read'))).toBe(
      'LICENSE_REQUIRED',
    );
  });

  test('status reports the window', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    const s = await service.status(OWNER_WHO);
    expect(s.licensed).toBe(false);
    expect(s.readOnly).toBe(true);
    expect(s.readOnlyUntil).toBeInstanceOf(Date);
  });

  test('managing access is refused in the window', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    expect(await code(service.setAccess(OWNER_WHO, STAFF, true))).toBe(
      'DRIVE_READ_ONLY',
    );
  });

  test('the upload link needs an active plan', async () => {
    licensed = false;
    expiresAt = daysAgo(10);
    expect(await code(service.assertOwnerCanWrite(OWNER))).toBe(
      'DRIVE_READ_ONLY',
    );
    licensed = true;
    expect(await code(service.assertOwnerCanWrite(OWNER))).toBe('ok');
  });
});

describe('DriveAccessService.setAccess and listMembers', () => {
  test('only the owner can change access', async () => {
    expect(
      await code(
        service.setAccess({ accountId: STAFF, businessId: BIZ }, STAFF, true),
      ),
    ).toBe('FORBIDDEN');
  });

  test('access can only be given to a member of the business', async () => {
    expect(
      await code(
        service.setAccess(
          { accountId: OWNER, businessId: BIZ },
          OUTSIDER,
          true,
        ),
      ),
    ).toBe('NOT_FOUND');
  });

  test('the owner sees members with their access', async () => {
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, true);
    expect(
      await service.listMembers({ accountId: OWNER, businessId: BIZ }),
    ).toEqual([
      {
        accountId: STAFF,
        name: 'Sunil',
        phone: '+919800000001',
        role: 'staff',
        hasAccess: true,
      },
    ]);
    expect(
      await code(service.listMembers({ accountId: STAFF, businessId: BIZ })),
    ).toBe('FORBIDDEN');
  });
});
