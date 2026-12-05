import { createHmac, randomBytes, scrypt, timingSafeEqual } from 'node:crypto';

const SCRYPT_N = 16384;
const SCRYPT_R = 8;
const SCRYPT_P = 1;
const KEY_LEN = 64;

function scryptAsync(
  password: string,
  salt: Buffer,
  n: number,
  r: number,
  p: number,
): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    scrypt(
      password,
      salt,
      KEY_LEN,
      { N: n, r, p, maxmem: 128 * n * r * 2 },
      (error, key) => (error ? reject(error) : resolve(key)),
    );
  });
}

export async function hashPassword(password: string): Promise<string> {
  const salt = randomBytes(16);
  const key = await scryptAsync(password, salt, SCRYPT_N, SCRYPT_R, SCRYPT_P);
  return `scrypt$${SCRYPT_N}$${SCRYPT_R}$${SCRYPT_P}$${salt.toString('base64')}$${key.toString('base64')}`;
}

export async function verifyPassword(
  password: string,
  stored: string,
): Promise<boolean> {
  const [scheme, n, r, p, saltB64, keyB64] = stored.split('$');
  if (scheme !== 'scrypt' || !n || !r || !p || !saltB64 || !keyB64) {
    return false;
  }
  const expected = Buffer.from(keyB64, 'base64');
  const actual = await scryptAsync(
    password,
    Buffer.from(saltB64, 'base64'),
    Number(n),
    Number(r),
    Number(p),
  );
  return actual.length === expected.length && timingSafeEqual(actual, expected);
}

/** Verified against when the email is unknown, so timing does not reveal accounts. */
let dummyHash: Promise<string> | null = null;
export function dummyPasswordHash(): Promise<string> {
  dummyHash ??= hashPassword(randomBytes(12).toString('hex'));
  return dummyHash;
}

export type PasswordIssue = string | null;

/** Admin passwords are the keys to customer licences: require length and variety. */
export function checkPasswordStrength(password: string): PasswordIssue {
  if (password.length < 12) return 'Password must be at least 12 characters.';
  if (password.length > 200) return 'Password is too long.';
  const classes = [/[a-z]/, /[A-Z]/, /\d/, /[^A-Za-z0-9]/].filter((re) =>
    re.test(password),
  ).length;
  if (classes < 3) {
    return 'Use at least three of: lowercase, uppercase, digits, symbols.';
  }
  return null;
}

// ---- Signed session tokens (HS256) ---------------------------------------

export type AdminTokenPurpose = 'session';

export type AdminTokenPayload = {
  sub: string;
  purpose: AdminTokenPurpose;
  /** admin_users.token_version at issue time. */
  tv: number;
  /** Seconds since epoch. */
  iat: number;
  exp: number;
  /** When the interactive login happened; bounds how long refresh may extend. */
  auth: number;
};

const b64url = (input: Buffer | string) =>
  Buffer.from(input).toString('base64url');

export function signAdminToken(
  secret: string,
  claims: Omit<AdminTokenPayload, 'iat' | 'exp'> & { ttlSeconds: number },
  now = Date.now(),
): string {
  const iat = Math.floor(now / 1000);
  const { ttlSeconds, ...rest } = claims;
  const header = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify({ ...rest, iat, exp: iat + ttlSeconds }));
  const signature = createHmac('sha256', secret)
    .update(`${header}.${body}`)
    .digest('base64url');
  return `${header}.${body}.${signature}`;
}

export function verifyAdminToken(
  secret: string,
  token: string,
  expectedPurpose: AdminTokenPurpose,
  now = Date.now(),
): AdminTokenPayload | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [header, body, signature] = parts as [string, string, string];
  const expected = createHmac('sha256', secret)
    .update(`${header}.${body}`)
    .digest();
  const given = Buffer.from(signature, 'base64url');
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) {
    return null;
  }
  try {
    const head = JSON.parse(Buffer.from(header, 'base64url').toString());
    if (head.alg !== 'HS256') return null;
    const payload = JSON.parse(
      Buffer.from(body, 'base64url').toString(),
    ) as AdminTokenPayload;
    if (payload.purpose !== expectedPurpose) return null;
    if (typeof payload.exp !== 'number' || payload.exp * 1000 <= now) {
      return null;
    }
    if (typeof payload.sub !== 'string' || typeof payload.tv !== 'number') {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}
