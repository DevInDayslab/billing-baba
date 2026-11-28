import { computeIntegrationHmac } from '../shared/integration-hmac';
import { resolveIntegrationPlatformRequestUrl } from '../shared/integration-platform-url';

/** ponytail: cap peer RTT so status polling stays responsive under NW slowness */
const PEER_FETCH_TIMEOUT_MS = 8_000;

async function platformPeerFetch(
  url: string,
  init: RequestInit,
): Promise<Response | null> {
  try {
    return await fetch(url, {
      ...init,
      signal: AbortSignal.timeout(PEER_FETCH_TIMEOUT_MS),
    });
  } catch {
    return null;
  }
}
export type NazdikwalaVendorDisplayProfile = {
  vendor_display_name: string;
  public_shop_id: string;
  vendor_city?: string | null;
  vendor_state?: string | null;
  vendor_image_url?: string | null;
  vendor_verified?: boolean;
  business_type_label?: string | null;
};

export async function fetchNazdikwalaVendorDisplay(input: {
  baseUrl: string;
  platformSecret: string;
  nazdikwalaVendorId: string;
}): Promise<NazdikwalaVendorDisplayProfile | null> {
  const body = {
    schema_version: 1,
    nazdikwala_vendor_id: input.nazdikwalaVendorId,
  };
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(
    input.platformSecret,
    timestamp,
    payload,
  );
  const url = resolveIntegrationPlatformRequestUrl(
    input.baseUrl,
    '/integrations/billing-baba/platform/vendor-display',
  );
  const response = await platformPeerFetch(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': signature,
    },
    body: payload,
  });
  if (!response) {
    return null;
  }
  if (!response.ok) {
    return null;
  }
  const json = (await response.json()) as {
    data?: NazdikwalaVendorDisplayProfile;
  };
  const data = json.data;
  if (!data?.public_shop_id?.trim() && !data?.vendor_display_name?.trim()) {
    return null;
  }
  return {
    vendor_display_name: data.vendor_display_name?.trim() ?? '',
    public_shop_id: data.public_shop_id?.trim() ?? '',
    vendor_city: data.vendor_city?.trim() || null,
    vendor_state: data.vendor_state?.trim() || null,
    vendor_image_url: data.vendor_image_url?.trim() || null,
    vendor_verified: data.vendor_verified === true,
    business_type_label: data.business_type_label?.trim() || null,
  };
}

export type NazdikwalaLinkState = {
  connected: boolean;
  status: string;
  integration_id: string | null;
};

export async function fetchNazdikwalaLinkState(input: {
  baseUrl: string;
  platformSecret: string;
  nazdikwalaVendorId: string;
}): Promise<NazdikwalaLinkState | null> {
  const body = {
    schema_version: 1,
    nazdikwala_vendor_id: input.nazdikwalaVendorId,
  };
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(
    input.platformSecret,
    timestamp,
    payload,
  );
  const url = resolveIntegrationPlatformRequestUrl(
    input.baseUrl,
    '/integrations/billing-baba/platform/link-state',
  );
  const response = await platformPeerFetch(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-integration-timestamp': timestamp,
      'x-integration-signature': signature,
    },
    body: payload,
  });
  if (!response) {
    return null;
  }
  try {
    if (!response.ok) {
      return null;
    }
    const json = (await response.json()) as { data?: NazdikwalaLinkState };
    const data = json.data;
    if (!data || typeof data.connected !== 'boolean') {
      return null;
    }
    return {
      connected: data.connected,
      status: data.status ?? (data.connected ? 'CONNECTED' : 'DISCONNECTED'),
      integration_id: data.integration_id?.trim() || null,
    };
  } catch {
    return null;
  }
}

export async function notifyNazdikwalaPlatformDisconnect(input: {
  baseUrl: string;
  platformSecret: string;
  nazdikwalaVendorId: string;
  integrationId: string;
}): Promise<boolean> {
  const body = {
    schema_version: 1,
    nazdikwala_vendor_id: input.nazdikwalaVendorId,
    integration_id: input.integrationId,
  };
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(
    input.platformSecret,
    timestamp,
    payload,
  );
  const url = resolveIntegrationPlatformRequestUrl(
    input.baseUrl,
    '/integrations/billing-baba/platform/disconnect',
  );
  try {
    const response = await platformPeerFetch(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-integration-timestamp': timestamp,
        'x-integration-signature': signature,
      },
      body: payload,
    });
    return response?.ok === true;
  } catch {
    return false;
  }
}

export async function notifyNazdikwalaCatalogReconcile(input: {
  baseUrl: string;
  platformSecret: string;
  nazdikwalaVendorId: string;
}): Promise<void> {
  const body = {
    schema_version: 1,
    nazdikwala_vendor_id: input.nazdikwalaVendorId,
  };
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(
    input.platformSecret,
    timestamp,
    payload,
  );
  const url = resolveIntegrationPlatformRequestUrl(
    input.baseUrl,
    '/integrations/billing-baba/platform/catalog-reconcile',
  );
  try {
    await platformPeerFetch(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-integration-timestamp': timestamp,
        'x-integration-signature': signature,
      },
      body: payload,
    });
  } catch {
    // ponytail: catalog reconcile trigger is best-effort after display resync
  }
}

export async function notifyNazdikwalaRefreshLinkedBusiness(input: {
  baseUrl: string;
  platformSecret: string;
  nazdikwalaVendorId: string;
}): Promise<void> {
  const body = {
    schema_version: 1,
    nazdikwala_vendor_id: input.nazdikwalaVendorId,
  };
  const payload = JSON.stringify(body);
  const timestamp = String(Math.floor(Date.now() / 1000));
  const signature = computeIntegrationHmac(
    input.platformSecret,
    timestamp,
    payload,
  );
  const url = resolveIntegrationPlatformRequestUrl(
    input.baseUrl,
    '/integrations/billing-baba/platform/refresh-linked-business',
  );
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-integration-timestamp': timestamp,
        'x-integration-signature': signature,
      },
      body: payload,
    });
    if (!response.ok) {
      return;
    }
  } catch {
    // ponytail: peer refresh is best-effort; local resync already succeeded
  }
}
