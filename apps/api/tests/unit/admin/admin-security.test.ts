import { describe, expect, it } from 'bun:test';
import {
  ADMIN_PERMISSIONS,
  ALL_ADMIN_PERMISSIONS,
  resolvePermissions,
} from '../../../src/modules/admin/admin.permissions';
import {
  base32Decode,
  base32Encode,
  checkPasswordStrength,
  hashPassword,
  openSecret,
  sealSecret,
  signAdminToken,
  totpAt,
  verifyAdminToken,
  verifyPassword,
  verifyTotp,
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
    expect(verifyAdminToken(SECRET, token, 'totp')).toBeNull();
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

describe('TOTP', () => {
  // RFC 6238 appendix B test secret ("12345678901234567890").
  const rfcSecret = base32Encode(Buffer.from('12345678901234567890'));

  it('matches the RFC 6238 vector', () => {
    expect(base32Decode(rfcSecret).toString()).toBe('12345678901234567890');
    expect(totpAt(rfcSecret, 1)).toBe('287082'); // T = 59s
    expect(totpAt(rfcSecret, 37037036)).toBe('081804'); // T = 1111111080s
  });

  it('accepts adjacent steps and blocks replay', () => {
    const now = 59_000;
    expect(verifyTotp(rfcSecret, '287082', null, now)).toBe(1);
    expect(verifyTotp(rfcSecret, '287082', 1, now)).toBeNull();
    expect(verifyTotp(rfcSecret, '000000', null, now)).toBeNull();
    expect(verifyTotp(rfcSecret, 'abcdef', null, now)).toBeNull();
  });
});

describe('secret sealing', () => {
  it('round-trips and fails with the wrong key', () => {
    const sealed = sealSecret(SECRET, 'JBSWY3DPEHPK3PXP');
    expect(sealed).not.toContain('JBSWY3DP');
    expect(openSecret(SECRET, sealed)).toBe('JBSWY3DPEHPK3PXP');
    expect(() => openSecret('c'.repeat(40), sealed)).toThrow();
  });
});

describe('permissions', () => {
  it('gives super admin everything regardless of stored list', () => {
    expect(resolvePermissions('super_admin', []).size).toBe(
      ALL_ADMIN_PERMISSIONS.length,
    );
  });

  it('ignores unknown stored permissions for other roles', () => {
    const set = resolvePermissions('custom', ['coupons.view', 'made.up']);
    expect([...set]).toEqual(['coupons.view']);
  });

  it('keeps every permission described', () => {
    for (const key of ALL_ADMIN_PERMISSIONS) {
      expect(ADMIN_PERMISSIONS[key].length).toBeGreaterThan(5);
    }
  });
});
