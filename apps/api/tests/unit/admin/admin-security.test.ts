import { describe, expect, it } from 'bun:test';
import {
  ADMIN_PERMISSIONS,
  ALL_ADMIN_PERMISSIONS,
  resolvePermissions,
} from '../../../src/modules/admin/admin.permissions';
import {
  checkPasswordStrength,
  hashPassword,
  signAdminToken,
  verifyAdminToken,
  verifyPassword,
} from '../../../src/modules/admin/admin.security';

const SECRET = 'a'.repeat(40);

describe('password hashing', () => {
  it('verifies the right password and rejects the wrong one', async () => {
    const hash = await hashPassword('Correct-Horse-9');
    expect(hash.startsWith('scrypt$')).toBe(true);
    expect(await verifyPassword('Correct-Horse-9', hash)).toBe(true);
    expect(await verifyPassword('correct-horse-9', hash)).toBe(false);
  });

  it('salts every hash', async () => {
    expect(await hashPassword('Same-Password-1')).not.toBe(
      await hashPassword('Same-Password-1'),
    );
  });

  it('rejects malformed stored hashes', async () => {
    expect(await verifyPassword('x', 'plaintext')).toBe(false);
  });

  it('enforces strength rules', () => {
    expect(checkPasswordStrength('short1A!')).not.toBeNull();
    expect(checkPasswordStrength('alllowercaseletters')).not.toBeNull();
    expect(checkPasswordStrength('Long-Enough-Pass-1')).toBeNull();
  });
});

describe('admin tokens', () => {
  const claims = { sub: 'u1', purpose: 'session', tv: 3, auth: 1000 } as const;

  it('round-trips and checks purpose', () => {
    const token = signAdminToken(SECRET, { ...claims, ttlSeconds: 60 });
    expect(verifyAdminToken(SECRET, token, 'session')?.sub).toBe('u1');
  });

  it('rejects a different secret, tampering and expiry', () => {
    const token = signAdminToken(SECRET, { ...claims, ttlSeconds: 60 });
    expect(verifyAdminToken('b'.repeat(40), token, 'session')).toBeNull();
    const [h, , s] = token.split('.');
    const forged = Buffer.from(
      JSON.stringify({ ...claims, tv: 3, iat: 1, exp: 9_999_999_999 }),
    ).toString('base64url');
    expect(
      verifyAdminToken(SECRET, `${h}.${forged}.${s}`, 'session'),
    ).toBeNull();
    expect(
      verifyAdminToken(SECRET, token, 'session', Date.now() + 61_000),
    ).toBeNull();
  });

  it('rejects alg none style tokens', () => {
    const header = Buffer.from('{"alg":"none"}').toString('base64url');
    const body = Buffer.from(
      JSON.stringify({ ...claims, iat: 1, exp: 9_999_999_999 }),
    ).toString('base64url');
    expect(
      verifyAdminToken(SECRET, `${header}.${body}.`, 'session'),
    ).toBeNull();
  });
});
