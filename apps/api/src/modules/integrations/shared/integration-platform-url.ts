/**
 * Nazdikwala platform routes are under `/v1/integrations/billing-baba/...`.
 * `NAZDIKWALA_API_BASE_URL` may be host-only or already suffixed with `/v1`.
 */
export function resolveIntegrationPlatformRequestUrl(
  baseUrl: string,
  path: string,
): string {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  let base = baseUrl.replace(/\/$/, '');

  if (
    normalizedPath.startsWith('/integrations/') &&
    !base.endsWith('/v1')
  ) {
    return `${base}/v1${normalizedPath}`;
  }

  if (base.endsWith('/v1') && normalizedPath.startsWith('/v1/')) {
    base = base.slice(0, -'/v1'.length);
  }

  return `${base}${normalizedPath}`;
}
