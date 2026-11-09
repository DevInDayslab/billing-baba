/** v5.3 structured QR payload — no query-string secrets (avoids URI log leakage). */
const PAIRING_SCHEME = 'billingbaba';
const PAIRING_PATH = 'pairing/v1';

export type PairingQrPayload = {
  v: 1;
  c: string;
  p: string;
};

export function encodePairingQrPayload(
  linkChallengeId: string,
  challengeCode: string,
): string {
  const body: PairingQrPayload = {
    v: 1,
    c: linkChallengeId,
    p: challengeCode,
  };
  const token = Buffer.from(JSON.stringify(body), 'utf8').toString('base64url');
  return `${PAIRING_SCHEME}://${PAIRING_PATH}/${token}`;
}

export function decodePairingQrPayload(raw: string): PairingQrPayload | null {
  const trimmed = raw.trim();
  const prefix = `${PAIRING_SCHEME}://${PAIRING_PATH}/`;
  if (!trimmed.startsWith(prefix)) {
    return null;
  }
  const token = trimmed.slice(prefix.length).split(/[?#]/)[0];
  if (!token) {
    return null;
  }
  try {
    const json = JSON.parse(
      Buffer.from(token, 'base64url').toString('utf8'),
    ) as PairingQrPayload;
    if (
      json.v !== 1 ||
      typeof json.c !== 'string' ||
      typeof json.p !== 'string' ||
      !/^\d{6}$/.test(json.p)
    ) {
      return null;
    }
    return json;
  } catch {
    return null;
  }
}
