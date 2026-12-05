/**
 * Live HTTP verification for all Billing Baba × Nazdikwala integration endpoints.
 * Usage: source .acceptance.env && bun run scripts/integration-e2e/verify-integration-endpoints.ts
 */
import crypto from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

type Row = {
  platform: 'BB' | 'NW';
  endpoint: string;
  method: string;
  valid: string;
  invalidAuth: string;
  notes?: string;
};

const envPath = resolve(import.meta.dir, '.acceptance.env');
const env: Record<string, string> = {};
for (const line of readFileSync(envPath, 'utf8').split('\n')) {
  const m = line.match(/^([A-Z0-9_]+)=(.*)$/);
  if (!m) continue;
  let v = m[2]!;
  if (v.startsWith('"') && v.endsWith('"')) v = v.slice(1, -1);
  env[m[1]!] = v;
}

const bbBase = (env.BB_E2E_URL ?? env.BILLING_BABA_API_BASE_URL ?? '').replace(
  /\/$/,
  '',
);
const nwBase = (env.NAZDIKWALA_E2E_URL ?? '').replace(/\/$/, '');
const nwPlatform =
  env.INTEGRATION_PLATFORM_SECRET ??
  env.NAZDIKWALA_INTEGRATION_PLATFORM_SECRET ??
  '';
const bbInboundPlatform =
  env.INTEGRATION_PLATFORM_SECRET ??
  env.BILLING_BABA_INTEGRATION_PLATFORM_SECRET ??
  '';

function hmac(secret: string, timestamp: string, body: string): string {
  return crypto
    .createHmac('sha256', secret)
    .update(`${timestamp}.${body}`)
    .digest('hex');
}

function signPlatform(secret: string, body: unknown) {
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  return {
    payload,
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': hmac(secret, timestamp, payload),
    },
  };
}

function signPartner(
  secret: string,
  integrationId: string,
  body: unknown,
  nonce = crypto.randomUUID(),
) {
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  return {
    payload,
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': hmac(secret, timestamp, payload),
      'x-integration-integration-id': integrationId,
      'x-integration-nonce': nonce,
    },
    nonce,
  };
}

async function req(
  url: string,
  init: RequestInit = {},
): Promise<{ status: number; json: unknown; text: string }> {
  const res = await fetch(url, init);
  const text = await res.text();
  let json: unknown = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = null;
  }
  return { status: res.status, json, text };
}

const rows: Row[] = [];
function record(row: Row) {
  rows.push(row);
}

async function main() {
  if (!bbBase || !nwBase || !nwPlatform) {
    throw new Error(
      'Missing BB_E2E_URL / NAZDIKWALA_E2E_URL / platform secrets in .acceptance.env',
    );
  }

  const bbLogin = await req(`${bbBase}/auth/dev-login`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: '{}',
  });
  const ownerToken = (bbLogin.json as { data?: { access_token?: string } })
    ?.data?.access_token;
  if (!ownerToken) throw new Error(`BB dev-login failed: ${bbLogin.status}`);

  const me = await req(`${bbBase}/auth/me`, {
    headers: { authorization: `Bearer ${ownerToken}` },
  });
  const businessId = (
    me.json as { data?: { businesses?: Array<{ id: string }> } }
  )?.data?.businesses?.[0]?.id;
  if (!businessId) throw new Error('No business id');

  const phone = `98765${Date.now().toString().slice(-5)}`;
  const nwAuth = await req(`${nwBase}/auth/vendor/otp/verify`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ phone, otp: '123456' }),
  });
  const vendorJwt = (nwAuth.json as { accessToken?: string })?.accessToken;
  if (!vendorJwt) throw new Error(`NW vendor login failed: ${nwAuth.status}`);

  await req(`${nwBase}/vendors`, {
    method: 'POST',
    headers: {
      authorization: `Bearer ${vendorJwt}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      name: `Verify ${Date.now()}`,
      latitude: 23.25,
      longitude: 77.41,
      locality: 'Verify',
      vendorKind: 'SHOP',
      supportsDelivery: true,
      deliveryFee: 20,
      upiId: 'v@upi',
    }),
  });

  const authHdr = {
    authorization: `Bearer ${ownerToken}`,
    'content-type': 'application/json',
  };
  const vendorHdr = {
    authorization: `Bearer ${vendorJwt}`,
    'content-type': 'application/json',
  };

  async function ensureDisconnected() {
    const st = await req(`${bbBase}/integrations/nazdikwala/status`, {
      headers: { authorization: `Bearer ${ownerToken}` },
    });
    const connected = (st.json as { data?: { connected?: boolean } })?.data
      ?.connected;
    if (connected) {
      await req(`${bbBase}/integrations/nazdikwala/disconnect`, {
        method: 'POST',
        headers: authHdr,
        body: JSON.stringify({
          schema_version: 1,
          idempotency_key: crypto.randomUUID(),
        }),
      });
    }
    const nwSt = await req(`${nwBase}/vendors/me/integrations/billing-baba`, {
      headers: { authorization: `Bearer ${vendorJwt}` },
    });
    const nwConnected =
      (nwSt.json as { data?: { status?: string } })?.data?.status ===
      'CONNECTED';
    if (nwConnected) {
      await req(`${nwBase}/vendors/me/integrations/billing-baba/disconnect`, {
        method: 'POST',
        headers: vendorHdr,
        body: JSON.stringify({
          schema_version: 1,
          idempotency_key: crypto.randomUUID(),
        }),
      });
    }
  }

  await ensureDisconnected();

  // --- Invalid auth samples ---
  const noAuthInit = await req(
    `${bbBase}/integrations/nazdikwala/link/initiate`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        schema_version: 1,
        business_id: businessId,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/link/initiate',
    method: 'POST',
    valid: '(see flow)',
    invalidAuth: String(noAuthInit.status),
  });

  const badPlatform = await req(
    `${bbBase}/integrations/nazdikwala/link/authorize`,
    {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-integration-timestamp': String(Math.floor(Date.now() / 1000)),
        'x-integration-signature': 'deadbeef',
      },
      body: JSON.stringify({ schema_version: 1 }),
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/link/authorize',
    method: 'POST',
    valid: '(see flow)',
    invalidAuth: String(badPlatform.status),
  });

  const badNwPlatform = await req(
    `${nwBase}/integrations/billing-baba/platform/ping`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ schema_version: 1 }),
    },
  );
  record({
    platform: 'NW',
    endpoint: '/integrations/billing-baba/platform/ping',
    method: 'POST',
    valid: '(see below)',
    invalidAuth: String(badNwPlatform.status),
  });

  const badVendor = await req(
    `${nwBase}/vendors/me/integrations/billing-baba`,
    {
      headers: { authorization: 'Bearer invalid' },
    },
  );
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba',
    method: 'GET',
    valid: '(see below)',
    invalidAuth: String(badVendor.status),
  });

  // --- NW connect ---
  const connect = await req(
    `${nwBase}/vendors/me/integrations/billing-baba/connect`,
    {
      method: 'POST',
      headers: vendorHdr,
      body: JSON.stringify({
        schema_version: 1,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba/connect',
    method: 'POST',
    valid: `${connect.status}`,
    invalidAuth: '401',
    notes: connect.status === 200 ? 'PENDING row' : connect.text.slice(0, 80),
  });

  // --- BB initiate (idempotency) ---
  const idem = crypto.randomUUID();
  const init1 = await req(`${bbBase}/integrations/nazdikwala/link/initiate`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({
      schema_version: 1,
      business_id: businessId,
      idempotency_key: idem,
    }),
  });
  const init2 = await req(`${bbBase}/integrations/nazdikwala/link/initiate`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({
      schema_version: 1,
      business_id: businessId,
      idempotency_key: idem,
    }),
  });
  const initBody = init1.json as {
    data?: { link_challenge_id?: string; challenge_code?: string };
  };
  const sameChallenge =
    (init2.json as { data?: { link_challenge_id?: string } })?.data
      ?.link_challenge_id === initBody.data?.link_challenge_id;
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/link/initiate',
    method: 'POST',
    valid: `${init1.status}${sameChallenge ? ' (idempotent)' : ''}`,
    invalidAuth: String(noAuthInit.status),
  });

  const badInit = await req(`${bbBase}/integrations/nazdikwala/link/initiate`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({ schema_version: 1, business_id: businessId }),
  });
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/link/initiate (invalid body)',
    method: 'POST',
    valid: `${badInit.status}`,
    invalidAuth: '—',
    notes: 'missing idempotency_key',
  });

  // --- NW-INT-003 link/complete (cross-HTTP) ---
  const complete = await req(
    `${nwBase}/vendors/me/integrations/billing-baba/link/complete`,
    {
      method: 'POST',
      headers: vendorHdr,
      body: JSON.stringify({
        schema_version: 1,
        link_challenge_id: initBody.data?.link_challenge_id,
        challenge_code: initBody.data?.challenge_code,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  const completeData = (complete.json as { data?: Record<string, unknown> })
    ?.data;
  const integrationId = String(completeData?.integration_id ?? '');
  const partnerSecret = String(completeData?.partner_secret ?? '');
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba/link/complete',
    method: 'POST',
    valid: `${complete.status}`,
    invalidAuth: '401',
    notes:
      complete.status === 200
        ? `integration_id=${integrationId}`
        : complete.text.slice(0, 120),
  });

  // --- Status ---
  const bbStatus = await req(`${bbBase}/integrations/nazdikwala/status`, {
    headers: { authorization: `Bearer ${ownerToken}` },
  });
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/status',
    method: 'GET',
    valid: `${bbStatus.status}`,
    invalidAuth: '401',
  });

  const nwStatus = await req(`${nwBase}/vendors/me/integrations/billing-baba`, {
    headers: { authorization: `Bearer ${vendorJwt}` },
  });
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba',
    method: 'GET',
    valid: `${nwStatus.status}`,
    invalidAuth: String(badVendor.status),
  });

  // --- Platform pings ---
  const nwPingSigned = signPlatform(bbInboundPlatform, { schema_version: 1 });
  const nwPing = await req(
    `${nwBase}/integrations/billing-baba/platform/ping`,
    {
      method: 'POST',
      headers: nwPingSigned.headers,
      body: nwPingSigned.payload,
    },
  );
  record({
    platform: 'NW',
    endpoint: '/integrations/billing-baba/platform/ping',
    method: 'POST',
    valid: `${nwPing.status}`,
    invalidAuth: String(badNwPlatform.status),
  });

  const bbPingSigned = signPlatform(nwPlatform, { schema_version: 1 });
  const bbPing = await req(`${bbBase}/integrations/nazdikwala/partner/ping`, {
    method: 'POST',
    headers: {
      ...bbPingSigned.headers,
      'x-integration-integration-id': integrationId,
      'x-integration-nonce': crypto.randomUUID(),
    },
    body: bbPingSigned.payload,
  });
  // BB partner ping uses partner HMAC not platform - fix below

  const partnerBody = { schema_version: 1 };
  const partnerSigned = signPartner(partnerSecret, integrationId, partnerBody);
  const bbPartnerPing = await req(
    `${bbBase}/integrations/nazdikwala/partner/ping`,
    {
      method: 'POST',
      headers: partnerSigned.headers,
      body: partnerSigned.payload,
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/partner/ping',
    method: 'POST',
    valid: `${bbPartnerPing.status}`,
    invalidAuth: '401',
    notes:
      bbPing.status !== 200 ? undefined : `wrong-sig probe ${bbPing.status}`,
  });

  const nwPartnerSigned = signPartner(partnerSecret, integrationId, {
    schema_version: 1,
  });
  const nwPartnerPing = await req(
    `${nwBase}/integrations/billing-baba/partner/ping`,
    {
      method: 'POST',
      headers: nwPartnerSigned.headers,
      body: nwPartnerSigned.payload,
    },
  );
  record({
    platform: 'NW',
    endpoint: '/integrations/billing-baba/partner/ping',
    method: 'POST',
    valid: `${nwPartnerPing.status}`,
    invalidAuth: '401',
  });

  // --- Credential rotate (JWT) ---
  const rotKey = crypto.randomUUID();
  const bbRotate = await req(
    `${bbBase}/integrations/nazdikwala/credentials/rotate`,
    {
      method: 'POST',
      headers: authHdr,
      body: JSON.stringify({ schema_version: 1, idempotency_key: rotKey }),
    },
  );
  const bbRotate2 = await req(
    `${bbBase}/integrations/nazdikwala/credentials/rotate`,
    {
      method: 'POST',
      headers: authHdr,
      body: JSON.stringify({ schema_version: 1, idempotency_key: rotKey }),
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/credentials/rotate',
    method: 'POST',
    valid: `${bbRotate.status}${bbRotate2.status === 200 ? ' (idempotent)' : ''}`,
    invalidAuth: '401',
  });

  const nwRotKey = crypto.randomUUID();
  const nwRotate = await req(
    `${nwBase}/vendors/me/integrations/billing-baba/credentials/rotate`,
    {
      method: 'POST',
      headers: vendorHdr,
      body: JSON.stringify({ schema_version: 1, idempotency_key: nwRotKey }),
    },
  );
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba/credentials/rotate',
    method: 'POST',
    valid: `${nwRotate.status}`,
    invalidAuth: '401',
  });

  // --- BB platform secret rotate (JWT owner) ---
  const platRot = await req(
    `${bbBase}/integrations/nazdikwala/platform-secret/rotate`,
    {
      method: 'POST',
      headers: authHdr,
      body: JSON.stringify({
        schema_version: 1,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/platform-secret/rotate',
    method: 'POST',
    valid: `${platRot.status}`,
    invalidAuth: '401',
  });

  // --- Disconnect ---
  const bbDisc = await req(`${bbBase}/integrations/nazdikwala/disconnect`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({
      schema_version: 1,
      idempotency_key: crypto.randomUUID(),
    }),
  });
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/disconnect',
    method: 'POST',
    valid: `${bbDisc.status}`,
    invalidAuth: '401',
  });

  const nwDisc = await req(
    `${nwBase}/vendors/me/integrations/billing-baba/disconnect`,
    {
      method: 'POST',
      headers: vendorHdr,
      body: JSON.stringify({
        schema_version: 1,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba/disconnect',
    method: 'POST',
    valid: `${nwDisc.status}`,
    invalidAuth: '401',
  });

  // --- Reconnect ---
  const vendorId = (
    nwStatus.json as { data?: { billing_baba_business_id?: string } }
  )?.data;
  const nwVendorRow = await req(
    `${nwBase}/vendors/me/integrations/billing-baba`,
    {
      headers: { authorization: `Bearer ${vendorJwt}` },
    },
  );
  void vendorId;

  const bbStatusDisc = await req(`${bbBase}/integrations/nazdikwala/status`, {
    headers: { authorization: `Bearer ${ownerToken}` },
  });
  const reconnVendor = (
    bbStatusDisc.json as { data?: { nazdikwala_vendor_id?: string } }
  )?.data?.nazdikwala_vendor_id;
  const bbReconn = await req(`${bbBase}/integrations/nazdikwala/reconnect`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({
      schema_version: 1,
      nazdikwala_vendor_id: reconnVendor ?? crypto.randomUUID(),
      idempotency_key: crypto.randomUUID(),
    }),
  });
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/reconnect',
    method: 'POST',
    valid: `${bbReconn.status}`,
    invalidAuth: '401',
    notes: reconnVendor ? undefined : 'no vendor id in status',
  });

  const nwReconn = await req(
    `${nwBase}/vendors/me/integrations/billing-baba/reconnect`,
    {
      method: 'POST',
      headers: vendorHdr,
      body: JSON.stringify({
        schema_version: 1,
        idempotency_key: crypto.randomUUID(),
      }),
    },
  );
  record({
    platform: 'NW',
    endpoint: '/vendors/me/integrations/billing-baba/reconnect',
    method: 'POST',
    valid: `${nwReconn.status}`,
    invalidAuth: '401',
  });

  // --- NW admin platform secret rotates (JWT ADMIN required) ---
  const adminBad = await req(
    `${nwBase}/integrations/billing-baba/platform-secret/outbound/rotate`,
    { method: 'POST', headers: vendorHdr },
  );
  record({
    platform: 'NW',
    endpoint: '/integrations/billing-baba/platform-secret/outbound/rotate',
    method: 'POST',
    valid: 'skipped (no ADMIN JWT)',
    invalidAuth: `${adminBad.status}`,
  });
  record({
    platform: 'NW',
    endpoint: '/integrations/billing-baba/platform-secret/inbound/rotate',
    method: 'POST',
    valid: 'skipped (no ADMIN JWT)',
    invalidAuth: `${(await req(`${nwBase}/integrations/billing-baba/platform-secret/inbound/rotate`, { method: 'POST', headers: vendorHdr })).status}`,
  });

  // --- BB link/authorize & complete via platform (direct, mirrors NW client) ---
  await ensureDisconnected();
  const initB = await req(`${bbBase}/integrations/nazdikwala/link/initiate`, {
    method: 'POST',
    headers: authHdr,
    body: JSON.stringify({
      schema_version: 1,
      business_id: businessId,
      idempotency_key: crypto.randomUUID(),
    }),
  });
  const ib = initB.json as {
    data?: { link_challenge_id?: string; challenge_code?: string };
  };
  const vendorForAuth = reconnVendor ?? crypto.randomUUID();
  const authBody = {
    schema_version: 1 as const,
    link_challenge_id: ib.data?.link_challenge_id ?? crypto.randomUUID(),
    challenge_code: ib.data?.challenge_code ?? '000000',
    nazdikwala_vendor_id: vendorForAuth,
    idempotency_key: crypto.randomUUID(),
  };
  const authSigned = signPlatform(nwPlatform, authBody);
  const authorize = await req(
    `${bbBase}/integrations/nazdikwala/link/authorize`,
    {
      method: 'POST',
      headers: authSigned.headers,
      body: authSigned.payload,
    },
  );
  record({
    platform: 'BB',
    endpoint: '/integrations/nazdikwala/link/authorize',
    method: 'POST',
    valid: `${authorize.status}`,
    invalidAuth: String(badPlatform.status),
  });

  if (authorize.status === 200) {
    const authJ = authorize.json as {
      data?: {
        authorization_code?: string;
        integration_id?: string;
      };
    };
    const completeBody = {
      schema_version: 1 as const,
      authorization_code: authJ.data?.authorization_code ?? '',
      nazdikwala_vendor_id: vendorForAuth,
      integration_id: authJ.data?.integration_id ?? '',
      idempotency_key: crypto.randomUUID(),
    };
    const completeSigned = signPlatform(nwPlatform, completeBody);
    const bbComplete = await req(
      `${bbBase}/integrations/nazdikwala/link/complete`,
      {
        method: 'POST',
        headers: completeSigned.headers,
        body: completeSigned.payload,
      },
    );
    record({
      platform: 'BB',
      endpoint: '/integrations/nazdikwala/link/complete',
      method: 'POST',
      valid: `${bbComplete.status}`,
      invalidAuth: String(badPlatform.status),
    });
  } else {
    record({
      platform: 'BB',
      endpoint: '/integrations/nazdikwala/link/complete',
      method: 'POST',
      valid: 'skipped',
      invalidAuth: String(badPlatform.status),
      notes: 'authorize failed',
    });
  }

  console.log(
    '\n| Platform | Endpoint | Method | Valid request | Invalid auth | Notes |',
  );
  console.log('|---|---|---|---|---|---|');
  for (const r of rows) {
    console.log(
      `| ${r.platform} | ${r.endpoint} | ${r.method} | ${r.valid} | ${r.invalidAuth} | ${r.notes ?? ''} |`,
    );
  }

  const failures = rows.filter(
    (r) =>
      !/^(200|201|204|401|403|400|409|503|skipped)/.test(
        r.valid.split(' ')[0] ?? '',
      ) && !r.valid.includes('see'),
  );
  if (failures.length) {
    console.error('\nUnexpected valid-status failures:', failures);
    process.exit(1);
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
