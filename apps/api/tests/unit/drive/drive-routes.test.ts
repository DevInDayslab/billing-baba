import { beforeEach, describe, expect, test } from 'bun:test';
import Fastify, { type FastifyInstance, type FastifyRequest } from 'fastify';
import { registerErrorHandler } from '../../../src/middleware/error.middleware';
import { createDriveAppRoutes } from '../../../src/modules/drive/drive.routes';
import { DriveService } from '../../../src/modules/drive/drive.service';
import { DriveAccessService } from '../../../src/modules/drive/drive-access';
import { asProvider, FakeDriveStore, FakeProvider } from './fakes';

const BIZ = '9d8c7b6a-5f4e-4d3c-a2b1-0f9e8d7c6b5a';
const OWNER = '0f6c1d2e-3a4b-4c5d-8e6f-7a8b9c0d1e2f';
const STAFF = '5b2a9c7d-1e3f-4a6b-9c8d-2e4f6a8b0c1d';

let app: FastifyInstance;
let grants: Set<string>;
let licensed: boolean;
let expiresAt: string | null;
let store: FakeDriveStore;

async function build(quotaBytes = 1000) {
  store = new FakeDriveStore();
  const drive = new DriveService(store, asProvider(new FakeProvider()), {
    environment: 'test' as never,
    quotaBytes,
  });
  const access = new DriveAccessService(
    {
      hasGrant: async (_b, a) => grants.has(a),
      setGrant: async (_b, a, _g, on) => {
        if (on) grants.add(a);
        else grants.delete(a);
      },
      isActiveMember: async (_b, a) => a === STAFF,
      listMembers: async () => [],
    },
    {
      resolveOwnerAccountIdForBusiness: async () => OWNER,
      getAccountEntitlements: async () => ({ licensed, expiresAt }),
    },
  );
  app = Fastify();
  registerErrorHandler(app);
  await app.register(
    createDriveAppRoutes({
      drive,
      access,
      // Test auth: the caller's account comes from a header.
      preHandler: [
        async (request: FastifyRequest) => {
          request.accountId = String(request.headers['x-account']);
          request.businessId = BIZ;
        },
      ],
    }),
  );
  await app.ready();
}

const as = (account: string) => ({ 'x-account': account });

beforeEach(async () => {
  grants = new Set();
  licensed = true;
  expiresAt = null;
  await build();
});

describe('GET /me', () => {
  test('an unlicensed business gets 200 with licensed:false', async () => {
    licensed = false;
    const r = await app.inject({
      method: 'GET',
      url: '/me',
      headers: as(STAFF),
    });
    expect(r.statusCode).toBe(200);
    expect(r.json().data).toEqual({
      licensed: false,
      has_access: false,
      is_owner: false,
      read_only: false,
      read_only_until: null,
    });
  });
});

describe('access rules on file routes', () => {
  test('a member without access gets 403 DRIVE_ACCESS_DENIED', async () => {
    const r = await app.inject({
      method: 'GET',
      url: '/files',
      headers: as(STAFF),
    });
    expect(r.statusCode).toBe(403);
    expect(r.body).toContain('DRIVE_ACCESS_DENIED');
  });

  test('an unlicensed business cannot list files', async () => {
    licensed = false;
    const r = await app.inject({
      method: 'GET',
      url: '/files',
      headers: as(OWNER),
    });
    expect(r.statusCode).toBe(403);
    expect(r.body).toContain('LICENSE_REQUIRED');
  });

  test("a member with access sees and uploads to the owner's Drive", async () => {
    grants.add(STAFF);
    const up = await app.inject({
      method: 'PUT',
      url: '/files?name=bill.pdf&type=application/pdf',
      headers: { ...as(STAFF), 'content-type': 'application/pdf' },
      payload: Buffer.alloc(100, 1),
    });
    expect(up.statusCode).toBe(200);
    expect(up.json().data.file.title).toBeTruthy();
    const list = await app.inject({
      method: 'GET',
      url: '/files',
      headers: as(OWNER),
    });
    expect(list.json().data).toHaveLength(1);
    expect(store.rows[0]?.accountId).toBe(OWNER);
  });

  test('an upload over the quota is refused with 413', async () => {
    grants.add(STAFF);
    const r = await app.inject({
      method: 'PUT',
      url: '/files?name=big.pdf&type=application/pdf',
      headers: { ...as(STAFF), 'content-type': 'application/pdf' },
      payload: Buffer.alloc(2000, 1),
    });
    expect(r.statusCode).toBe(413);
    expect(r.body).toContain('Your Drive is full');
  });
});

describe('managing access', () => {
  test('the owner turns access on and off for a member', async () => {
    const on = await app.inject({
      method: 'PUT',
      url: `/access/${STAFF}`,
      headers: as(OWNER),
      payload: { enabled: true },
    });
    expect(on.statusCode).toBe(200);
    expect(grants.has(STAFF)).toBe(true);
    await app.inject({
      method: 'PUT',
      url: `/access/${STAFF}`,
      headers: as(OWNER),
      payload: { enabled: false },
    });
    expect(grants.has(STAFF)).toBe(false);
  });

  test('a member cannot change access', async () => {
    grants.add(STAFF);
    const r = await app.inject({
      method: 'PUT',
      url: `/access/${STAFF}`,
      headers: as(STAFF),
      payload: { enabled: false },
    });
    expect(r.statusCode).toBe(403);
  });
});

describe('view-only window after the plan ends', () => {
  const tenDaysAgo = () => new Date(Date.now() - 10 * 86_400_000).toISOString();

  const upload = () =>
    app.inject({
      method: 'PUT',
      url: '/files?name=bill.pdf&type=application/pdf',
      headers: { ...as(OWNER), 'content-type': 'application/pdf' },
      payload: Buffer.alloc(100, 1),
    });

  test('/me reports read-only with its end date', async () => {
    licensed = false;
    expiresAt = tenDaysAgo();
    const r = await app.inject({
      method: 'GET',
      url: '/me',
      headers: as(OWNER),
    });
    const data = r.json().data;
    expect(data.licensed).toBe(false);
    expect(data.read_only).toBe(true);
    expect(Date.parse(data.read_only_until)).toBe(
      Date.parse(expiresAt as string) + 45 * 86_400_000,
    );
  });

  test('files can be listed and opened but not uploaded or deleted', async () => {
    expect((await upload()).statusCode).toBe(200);
    const id = store.rows[0]?.id as string;
    licensed = false;
    expiresAt = tenDaysAgo();

    const list = await app.inject({
      method: 'GET',
      url: '/files',
      headers: as(OWNER),
    });
    expect(list.statusCode).toBe(200);
    expect(list.json().data).toHaveLength(1);
    const usage = await app.inject({
      method: 'GET',
      url: '/usage',
      headers: as(OWNER),
    });
    expect(usage.statusCode).toBe(200);
    const open = await app.inject({
      method: 'GET',
      url: `/files/${id}/url`,
      headers: as(OWNER),
    });
    expect(open.statusCode).toBe(200);

    const up = await upload();
    expect(up.statusCode).toBe(403);
    expect(up.body).toContain('DRIVE_READ_ONLY');
    const del = await app.inject({
      method: 'DELETE',
      url: `/files/${id}`,
      headers: as(OWNER),
    });
    expect(del.statusCode).toBe(403);
    expect(del.body).toContain('DRIVE_READ_ONLY');
    expect(store.rows).toHaveLength(1);
  });

  test('after the window even listing is refused', async () => {
    licensed = false;
    expiresAt = new Date(Date.now() - 46 * 86_400_000).toISOString();
    const r = await app.inject({
      method: 'GET',
      url: '/files',
      headers: as(OWNER),
    });
    expect(r.statusCode).toBe(403);
    expect(r.body).toContain('LICENSE_REQUIRED');
  });
});
