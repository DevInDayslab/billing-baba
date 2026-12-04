import { beforeEach, describe, expect, test } from 'bun:test';
import {
  type DriveAccessStore,
  DriveAccessService,
} from '../../../src/modules/drive/drive-access';
import { AppError } from '../../../src/shared/errors/app-error';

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
let service: DriveAccessService;

beforeEach(() => {
  store = new FakeAccessStore();
  licensed = true;
  service = new DriveAccessService(store, {
    resolveOwnerAccountIdForBusiness: async (b) => (b === BIZ ? OWNER : null),
    assertBusinessOperational: async () => {
      if (!licensed)
        throw new AppError('LICENSE_REQUIRED', 'An active plan is required', 403);
    },
  });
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
    expect(await service.resolve({ accountId: OWNER, businessId: BIZ })).toEqual({
      scope: { accountId: OWNER, businessId: BIZ },
      isOwner: true,
    });
  });

  test('a member without access is refused', async () => {
    expect(
      await code(service.resolve({ accountId: STAFF, businessId: BIZ })),
    ).toBe('DRIVE_ACCESS_DENIED');
  });

  test("a member with access uses the owner's Drive", async () => {
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, true);
    expect(await service.resolve({ accountId: STAFF, businessId: BIZ })).toEqual({
      scope: { accountId: OWNER, businessId: BIZ },
      isOwner: false,
    });
  });

  test('revoking access takes effect at once', async () => {
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, true);
    await service.setAccess({ accountId: OWNER, businessId: BIZ }, STAFF, false);
    expect(
      await code(service.resolve({ accountId: STAFF, businessId: BIZ })),
    ).toBe('DRIVE_ACCESS_DENIED');
  });

  test('an unlicensed business is refused with the licence error', async () => {
    licensed = false;
    expect(
      await code(service.resolve({ accountId: OWNER, businessId: BIZ })),
    ).toBe('LICENSE_REQUIRED');
  });

  test('an unknown business is not found', async () => {
    expect(
      await code(service.resolve({ accountId: OWNER, businessId: 'nope' })),
    ).toBe('BUSINESS_NOT_FOUND');
  });
});

describe('DriveAccessService.status', () => {
  test('reports licence and access without throwing', async () => {
    licensed = false;
    expect(await service.status({ accountId: STAFF, businessId: BIZ })).toEqual({
      licensed: false,
      hasAccess: false,
      isOwner: false,
    });
    licensed = true;
    expect(await service.status({ accountId: OWNER, businessId: BIZ })).toEqual({
      licensed: true,
      hasAccess: true,
      isOwner: true,
    });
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
        service.setAccess({ accountId: OWNER, businessId: BIZ }, OUTSIDER, true),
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
