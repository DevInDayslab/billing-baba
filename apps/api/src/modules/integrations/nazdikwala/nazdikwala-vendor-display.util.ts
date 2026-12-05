import type { NazdikwalaVendorDisplayProfile } from './nazdikwala-peer-client';

export type VendorDisplaySnapshot = {
  vendorName: string | null;
  publicShopId: string | null;
  city: string | null;
  state: string | null;
  imageUrl: string | null;
  verified: boolean;
  businessType: string | null;
  connectedAt: string | null;
};

function readString(
  settings: Record<string, unknown>,
  key: string,
): string | null {
  const value = settings[key];
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

export function resolveNazdikwalaAssetUrl(
  apiBaseUrl: string | undefined,
  url: string | null | undefined,
): string | null {
  if (!url?.trim()) return null;
  const trimmed = url.trim();
  if (/^https?:\/\//i.test(trimmed)) return trimmed;
  if (!apiBaseUrl?.trim()) return null;

  let base = apiBaseUrl.replace(/\/$/, '');
  const path = trimmed.startsWith('/') ? trimmed : `/${trimmed}`;

  // NAZDIKWALA_API_BASE_URL is often …/v1; media paths are already /v1/media/….
  if (path.startsWith('/v1/') && base.endsWith('/v1')) {
    base = base.slice(0, -'/v1'.length);
  }

  return `${base}${path}`;
}

export function vendorDisplayFromSettings(
  settings: Record<string, unknown>,
): VendorDisplaySnapshot {
  const verified = settings.nazdikwala_vendor_verified;
  return {
    vendorName: readString(settings, 'nazdikwala_vendor_display_name'),
    publicShopId: readString(settings, 'nazdikwala_public_shop_id'),
    city: readString(settings, 'nazdikwala_vendor_city'),
    state: readString(settings, 'nazdikwala_vendor_state'),
    imageUrl: readString(settings, 'nazdikwala_vendor_image_url'),
    verified: verified === true || verified === 'true',
    businessType: readString(settings, 'nazdikwala_business_type'),
    connectedAt: readString(settings, 'nazdikwala_connected_at'),
  };
}

export function settingsPatchFromVendorProfile(
  profile: NazdikwalaVendorDisplayProfile,
  options?: { connectedAt?: Date; force?: boolean },
): Record<string, unknown> {
  const patch: Record<string, unknown> = {};
  if (options?.force) {
    patch.nazdikwala_vendor_display_name =
      profile.vendor_display_name?.trim() || null;
    patch.nazdikwala_public_shop_id = profile.public_shop_id?.trim() || null;
    patch.nazdikwala_vendor_city = profile.vendor_city?.trim() || null;
    patch.nazdikwala_vendor_state = profile.vendor_state?.trim() || null;
    patch.nazdikwala_vendor_image_url =
      profile.vendor_image_url?.trim() || null;
    patch.nazdikwala_business_type =
      profile.business_type_label?.trim() || null;
    patch.nazdikwala_vendor_verified = profile.vendor_verified === true;
  } else {
    if (profile.vendor_display_name?.trim()) {
      patch.nazdikwala_vendor_display_name = profile.vendor_display_name.trim();
    }
    if (profile.public_shop_id?.trim()) {
      patch.nazdikwala_public_shop_id = profile.public_shop_id.trim();
    }
    if (profile.vendor_city?.trim()) {
      patch.nazdikwala_vendor_city = profile.vendor_city.trim();
    }
    if (profile.vendor_state?.trim()) {
      patch.nazdikwala_vendor_state = profile.vendor_state.trim();
    }
    if (profile.vendor_image_url?.trim()) {
      patch.nazdikwala_vendor_image_url = profile.vendor_image_url.trim();
    }
    if (profile.business_type_label?.trim()) {
      patch.nazdikwala_business_type = profile.business_type_label.trim();
    }
    patch.nazdikwala_vendor_verified = profile.vendor_verified === true;
  }
  if (options?.connectedAt) {
    patch.nazdikwala_connected_at = options.connectedAt.toISOString();
  }
  return patch;
}

export function mergeVendorDisplay(
  settings: Record<string, unknown>,
  profile: NazdikwalaVendorDisplayProfile | null,
  apiBaseUrl: string | undefined,
  fallbackConnectedAt: Date | null,
): VendorDisplaySnapshot {
  const cached = vendorDisplayFromSettings(settings);
  const connectedAt =
    cached.connectedAt ??
    (fallbackConnectedAt ? fallbackConnectedAt.toISOString() : null);
  if (!profile) {
    return {
      ...cached,
      imageUrl: resolveNazdikwalaAssetUrl(apiBaseUrl, cached.imageUrl),
      connectedAt,
    };
  }
  return {
    vendorName: profile.vendor_display_name?.trim() || cached.vendorName,
    publicShopId: profile.public_shop_id?.trim() || cached.publicShopId,
    city: profile.vendor_city?.trim() || cached.city,
    state: profile.vendor_state?.trim() || cached.state,
    imageUrl: resolveNazdikwalaAssetUrl(
      apiBaseUrl,
      profile.vendor_image_url?.trim() || cached.imageUrl,
    ),
    verified: profile.vendor_verified === true || cached.verified,
    businessType: profile.business_type_label?.trim() || cached.businessType,
    connectedAt,
  };
}

export function needsVendorDisplayHydration(
  settings: Record<string, unknown>,
): boolean {
  const cached = vendorDisplayFromSettings(settings);
  return (
    !cached.vendorName ||
    !cached.publicShopId ||
    !cached.city ||
    !cached.businessType ||
    !cached.imageUrl ||
    !cached.connectedAt
  );
}
