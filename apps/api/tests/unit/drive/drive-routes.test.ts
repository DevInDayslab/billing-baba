import { beforeEach, describe, expect, test } from 'bun:test';
import Fastify, { type FastifyInstance, type FastifyRequest } from 'fastify';
import { registerErrorHandler } from '../../../src/middleware/error.middleware';
import { createDriveAppRoutes } from '../../../src/modules/drive/drive.routes';
import { DriveService } from '../../../src/modules/drive/drive.service';
import { DriveAccessService } from '../../../src/modules/drive/drive-access';
import { DriveLibraryService } from '../../../src/modules/drive/drive-library.service';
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
  const provider = new FakeProvider();
  const drive = new DriveService(store, asProvider(provider), {
    environment: 'test' as never,
    quotaBytes,
  });
  const library = new DriveLibraryService(store, asProvider(provider));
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
      library,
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

describe('folders, trash and copy', () => {
  const FOLDER = '22222222-2222-4222-8222-222222222222';
  const call = (
    method: 'GET' | 'POST' | 'PATCH' | 'PUT' | 'DELETE',
    url: string,
    payload?: object,
    account = OWNER,
  ) => app.inject({ method, url, payload, headers: as(account) });

  const makeFolder = (name = 'GST', account = OWNER) =>
    call('POST', '/folders', { id: FOLDER, name, parent_id: null }, account);

  const upload = async (query = '') => {
    const r = await app.inject({
      method: 'PUT',
      url: `/files?name=bill.pdf&type=application/pdf${query}`,
      headers: { ...as(OWNER), 'content-type': 'application/pdf' },
      payload: Buffer.alloc(100, 1),
    });
    return r.json().data.file as { id: string; folder_id: string | null };
  };

  const writes = (fileId: string) =>
    [
      ['POST', '/folders', { name: 'x', parent_id: null }],
      ['PATCH', `/folders/${FOLDER}`, { name: 'y' }],
      ['PATCH', `/files/${fileId}`, { starred: true }],
      ['POST', `/files/${fileId}/copy`, {}],
      ['POST', '/trash', { file_ids: [fileId], folder_ids: [] }],
      ['POST', '/trash/restore', { file_ids: [fileId], folder_ids: [] }],
      ['POST', '/trash/delete', { file_ids: [fileId], folder_ids: [] }],
      ['POST', '/trash/empty', {}],
    ] as const;

  test('tree lists folders and files for staff with a grant', async () => {
    grants.add(STAFF);
    await makeFolder('GST', STAFF);
    const f = await upload(`&folder_id=${FOLDER}`);
    expect(f.folder_id).toBe(FOLDER);
    const r = await call('GET', '/tree', undefined, STAFF);
    expect(r.statusCode).toBe(200);
    expect(r.json().data.folders[0]).toMatchObject({
      id: FOLDER,
      name: 'GST',
      parent_id: null,
      color: null,
      starred: false,
      trashed_at: null,
      trash_root_id: null,
    });
    expect(r.json().data.files[0]).toMatchObject({
      folder_id: FOLDER,
      starred: false,
      trashed_at: null,
      extension: 'pdf',
    });
  });

  test('staff without a grant are refused everywhere', async () => {
    const f = await upload();
    for (const [method, url, body] of [
      ['GET', '/tree', undefined],
      ...writes(f.id),
    ] as const) {
      const r = await call(method, url, body, STAFF);
      expect([url, r.statusCode, r.json().error.code]).toEqual([
        url,
        403,
        'DRIVE_ACCESS_DENIED',
      ]);
    }
  });

  test('after the plan ends the tree is readable but nothing changes', async () => {
    const f = await upload();
    licensed = false;
    expiresAt = new Date(Date.now() - 86_400_000).toISOString();
    expect((await call('GET', '/tree')).statusCode).toBe(200);
    for (const [method, url, body] of writes(f.id)) {
      const r = await call(method, url, body);
      expect([url, r.statusCode, r.json().error.code]).toEqual([
        url,
        403,
        'DRIVE_READ_ONLY',
      ]);
    }
  });

  test('rename, colour, star, move, copy, trash, restore and delete', async () => {
    await makeFolder();
    const f = await upload();
    const folder = await call('PATCH', `/folders/${FOLDER}`, {
      name: 'Tax',
      color: '#FF8800',
    });
    expect(folder.json().data).toMatchObject({
      name: 'Tax',
      color: '#FF8800',
    });
    const moved = await call('PATCH', `/files/${f.id}`, {
      title: 'March bill',
      folder_id: FOLDER,
      starred: true,
    });
    expect(moved.json().data).toMatchObject({
      title: 'March bill',
      folder_id: FOLDER,
      starred: true,
    });
    const copy = await call('POST', `/files/${f.id}/copy`, {});
    expect(copy.json().data.file.title).toBe('Copy of March bill');
    const items = { file_ids: [f.id], folder_ids: [] };
    expect((await call('POST', '/trash', items)).statusCode).toBe(200);
    expect((await call('POST', '/trash/restore', items)).statusCode).toBe(200);
    await call('POST', '/trash', items);
    const gone = await call('POST', '/trash/delete', items);
    expect(gone.json().data).toEqual({ freed_bytes: 100 });
    const emptied = await call('POST', '/trash/empty', {});
    expect(emptied.json().data).toEqual({ freed_bytes: 0 });
  });

  test('bad input is refused', async () => {
    await makeFolder();
    const loop = await call('PATCH', `/folders/${FOLDER}`, {
      parent_id: FOLDER,
    });
    expect([loop.statusCode, loop.json().error.code]).toEqual([
      400,
      'DRIVE_INVALID_MOVE',
    ]);
    const colour = await call('PATCH', `/folders/${FOLDER}`, {
      color: 'red',
    });
    expect(colour.statusCode).toBe(400);
  });

  test('the old delete still frees the space at once', async () => {
    const f = await upload();
    expect((await call('DELETE', `/files/${f.id}`)).statusCode).toBe(200);
    const usage = await call('GET', '/usage');
    expect(usage.json().data.used_bytes).toBe(0);
  });
});
