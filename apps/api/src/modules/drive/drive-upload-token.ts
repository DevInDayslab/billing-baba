import { createHmac, timingSafeEqual } from 'node:crypto';

export type UploadTokenClaims = {
  accountId: string;
  businessId: string;
  phoneE164: string;
};

const b64 = (s: string) => Buffer.from(s).toString('base64url');

/** Short-lived, self-contained link token (HMAC-signed, no database row). */
export function signUploadToken(
  claims: UploadTokenClaims,
  secret: string,
  ttlMs = 30 * 60_000,
  now = Date.now(),
): string {
  const body = b64(JSON.stringify({ ...claims, exp: now + ttlMs, v: 1 }));
  const sig = createHmac('sha256', `drive-upload:${secret}`)
    .update(body)
    .digest('base64url');
  return `${body}.${sig}`;
}

export function verifyUploadToken(
  token: string,
  secret: string,
  now = Date.now(),
): UploadTokenClaims | null {
  const [body, sig] = token.split('.');
  if (!body || !sig) return null;
  const expected = createHmac('sha256', `drive-upload:${secret}`)
    .update(body)
    .digest('base64url');
  const a = Buffer.from(sig);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  try {
    const c = JSON.parse(Buffer.from(body, 'base64url').toString());
    if (typeof c.exp !== 'number' || c.exp < now) return null;
    if (!c.accountId || !c.businessId || !c.phoneE164) return null;
    return {
      accountId: c.accountId,
      businessId: c.businessId,
      phoneE164: c.phoneE164,
    };
  } catch {
    return null;
  }
}

/** Token for a download link that carries a ready signed storage URL (see the /drive/dl route). */
export function signDownloadToken(
  url: string,
  secret: string,
  ttlMs = 15 * 60_000,
  now = Date.now(),
): string {
  const body = Buffer.from(
    JSON.stringify({ u: url, exp: now + ttlMs }),
  ).toString('base64url');
  const sig = createHmac('sha256', `drive-download:${secret}`)
    .update(body)
    .digest('base64url');
  return `${body}.${sig}`;
}

export function verifyDownloadToken(
  token: string,
  secret: string,
  now = Date.now(),
): string | null {
  const [body, sig] = token.split('.');
  if (!body || !sig) return null;
  const expected = createHmac('sha256', `drive-download:${secret}`)
    .update(body)
    .digest('base64url');
  const a = Buffer.from(sig);
  const b = Buffer.from(expected);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  try {
    const c = JSON.parse(Buffer.from(body, 'base64url').toString());
    if (typeof c.exp !== 'number' || c.exp < now || typeof c.u !== 'string')
      return null;
    return c.u;
  } catch {
    return null;
  }
}
