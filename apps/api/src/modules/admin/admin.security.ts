import {
  createCipheriv,
  createDecipheriv,
  createHash,
  createHmac,
  randomBytes,
  scrypt,
  timingSafeEqual,
} from 'node:crypto';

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

export type AdminTokenPurpose = 'session' | 'totp' | 'setup';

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

// ---- TOTP (RFC 6238, SHA-1, 6 digits, 30s) -------------------------------

const B32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

export function base32Encode(buf: Buffer): string {
  let bits = 0;
  let value = 0;
  let out = '';
  for (const byte of buf) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += B32[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += B32[(value << (5 - bits)) & 31];
  return out;
}

export function base32Decode(input: string): Buffer {
  let bits = 0;
  let value = 0;
  const bytes: number[] = [];
  for (const char of input.replace(/=+$/, '').toUpperCase()) {
    const idx = B32.indexOf(char);
    if (idx < 0) throw new Error('Invalid base32');
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      bytes.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return Buffer.from(bytes);
}

export function generateTotpSecret(): string {
  return base32Encode(randomBytes(20));
}

export function totpAt(secretB32: string, step: number): string {
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(step));
  const digest = createHmac('sha1', base32Decode(secretB32))
    .update(counter)
    .digest();
  const offset = (digest[digest.length - 1] as number) & 0xf;
  const code =
    (((digest[offset] as number) & 0x7f) << 24) |
    (((digest[offset + 1] as number) & 0xff) << 16) |
    (((digest[offset + 2] as number) & 0xff) << 8) |
    ((digest[offset + 3] as number) & 0xff);
  return String(code % 1_000_000).padStart(6, '0');
}

export const TOTP_PERIOD_SECONDS = 30;

/**
 * Returns the matching time-step (±1 step of clock drift) or null. The caller
 * stores it and rejects any step <= the last accepted one, blocking replay.
 */
export function verifyTotp(
  secretB32: string,
  code: string,
  lastAcceptedStep: number | null,
  now = Date.now(),
): number | null {
  if (!/^\d{6}$/.test(code)) return null;
  const current = Math.floor(now / 1000 / TOTP_PERIOD_SECONDS);
  for (const step of [current, current - 1, current + 1]) {
    if (lastAcceptedStep !== null && step <= lastAcceptedStep) continue;
    const expected = Buffer.from(totpAt(secretB32, step));
    const given = Buffer.from(code);
    if (timingSafeEqual(expected, given)) return step;
  }
  return null;
}

export function totpProvisioningUri(
  secretB32: string,
  email: string,
  issuer = 'Billing Baba Admin',
): string {
  const label = encodeURIComponent(`${issuer}:${email}`);
  return `otpauth://totp/${label}?secret=${secretB32}&issuer=${encodeURIComponent(issuer)}&algorithm=SHA1&digits=6&period=${TOTP_PERIOD_SECONDS}`;
}

// ---- TOTP secret sealing (AES-256-GCM, key derived from ADMIN_JWT_SECRET) --

function sealingKey(secret: string): Buffer {
  return createHash('sha256').update(`admin-totp-seal:${secret}`).digest();
}

export function sealSecret(secret: string, plaintext: string): string {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', sealingKey(secret), iv);
  const enc = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()]);
  return `${iv.toString('base64')}.${cipher.getAuthTag().toString('base64')}.${enc.toString('base64')}`;
}

export function openSecret(secret: string, sealed: string): string {
  const [iv, tag, enc] = sealed.split('.');
  if (!iv || !tag || !enc) throw new Error('Malformed sealed secret');
  const decipher = createDecipheriv(
    'aes-256-gcm',
    sealingKey(secret),
    Buffer.from(iv, 'base64'),
  );
  decipher.setAuthTag(Buffer.from(tag, 'base64'));
  return Buffer.concat([
    decipher.update(Buffer.from(enc, 'base64')),
    decipher.final(),
  ]).toString('utf8');
}
